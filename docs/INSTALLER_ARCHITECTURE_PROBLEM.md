# SolAgent Installer Architecture Problem

The problem is not in the steps or the LLM. The architectural error is that the installer mixed **state checking**, **state changing**, and **LLM recovery** into one flow and did not introduce a unified privilege model and check result model.

## What happened in the logs

1. `[Installer] isRoot=false` — SSH user `serj`, not root and not in the `docker` group.
2. The installation step executes commands with `sudo`:
   `sudo docker run -d --name xmobile-flexisip ...`
3. But `checkCommand` is executed **without** `sudo`:
   `docker ps | grep xmobile-flexisip`
4. As a result:
   - precheck fails with `permission denied` → the installer thinks Flexisip is not installed;
   - installation fails with `Conflict`, because a container with that name already exists;
   - LLM fixes `docker run` → the container comes up;
   - the final check again runs `docker ps` without `sudo` → again `permission denied`;
   - LLM receives the `checkCommand` itself as a "failed command" and starts "fixing" the check;
   - 3 attempts are exhausted, step 4 is marked failed, steps 5–8 are not executed.

## Architectural Causes

### 1. No unified privilege model

Installation and verification are performed in different privileged contexts:

- step commands go through `CommandPreparer.withSudoIfNeeded`;
- `_runPrecheck` and `_verifyGoal` call `runner.run(checkCommand)` directly, without preparation;
- `docker` is not in the list of commands requiring `sudo`.

Meanwhile, the check should answer the question "has the goal been achieved?", not depend on the fact that the documentation author forgot to add `sudo`. If installation goes via `sudo docker`, then the check should also go in the same context.

### 2. `exitCode != 0` of the check is treated the same for all reasons

The installer does not distinguish between:

- **predicate is false** — the container/port/file really does not exist, need to install;
- **check cannot be performed** — `permission denied`, `command not found`, `sudo` requires password, SSH failure.

`permission denied` from `docker ps` is not "Flexisip is not installed", it is "the installer cannot check the state". But the code treats any non-zero exit code as "goal not achieved": first it starts installation, then calls LLM.

### 3. LLM-fix is called on the check as a failed command

`_verifyGoal` on failure calls:

```dart
_handleFailure(command: checkCommand, ...)
```

That is, LLM receives the task "fix the command `docker ps | grep xmobile-flexisip`", although the problem is not in this command, but in the fact that the installer ran it without `sudo`. This is literally visible in the logs:

- LLM first fixes `docker run` (`Conflict`);
- then "fixes" `docker ps`, suggesting `sudo -E docker run ...` and `if docker ps` again without `sudo`;
- the check fails again.

LLM is used here as a replacement for a deterministic access rights and idempotence model. This is the architectural stupidity: **LLM should not receive false predicates and permission errors created by the installer itself**.

### 4. No model of idempotence and goal state

- The step executes a blind script from documentation: `docker run --name xmobile-flexisip` fails with `Conflict` if the container already exists.
- `docker rm -f` appeared only as an LLM improvisation.
- `checkCommand` of the form `docker ps | grep xmobile-flexisip` is too weak: it does not distinguish running/stopped, does not check permissions, health, ports, and actual readiness.
- After successful command fix, the final check may again fail for the same reason, and the step does not become `completed`.

### 5. Mixed retry quota

One quota of 3 attempts is spent on the chain "command failed → LLM fixed → check failed → LLM again", and the first error was deterministic and did not require LLM at all.

## In One Phrase

The installer does not have a **unified privilege context** and a **three-way check result** (`achieved` / `not achieved` / `check error`), therefore:

- the check is run without `sudo` where installation goes with `sudo`;
- a permission error is taken as a missing component;
- the check is passed to LLM as a failed command;
- LLM gets stuck treating the check symptom instead of fixing the execution model.

What needs to be fixed is not step 4 and not the LLM prompt, but the execution architecture: a unified privilege context for install/check/verify, a separate check result type, a ban on starting installation and LLM-fix on `check_error`, and idempotent state convergence operations in steps.
