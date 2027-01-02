# Installer (Installer Mode)

## What it is

A separate domain installation screen (not chat): a **deterministic flow** where RAG provides a plan and commands, the app executes them via SSH, and the LLM does not participate in the flow itself.

Entry: chat with server (`AgentChatScreen`) → **"Install Domain"** button → route `/servers/install` (`InstallerScreen`).

The installer is not mixed with chat: it has its own screen, its own state, and its own persistence. There is no longer an installer prompt (`installerPrompt`) or agent loop — the old prompt-based scheme has been removed.

## Components

| Component | File | Role |
|---|---|---|
| `InstallerScreen` | `lib/features/installer/presentation/installer_screen.dart` | UI: SSH connection (host-key dialogs), parameter dialog, steps, notifications, "Reset Installation" |
| `InstallerController` | `lib/features/installer/controller/installer_controller.dart` | State: plan, statuses, notifications, environment facts; step start/update/delete, persistence |
| `InstallerPlanBuilder`, `InstallerPlanParser` (`PlanParser`) | `.../services/installer_plan_builder.dart`, `.../parsing/installer_plan_parser.dart` | RAG → `00-plan.md` → steps (`N. Title \| <checkCommand in backticks>`) |
| `InstallerRagRepository` | `.../data/installer_rag_repository.dart` | Installer RAG queries (about, plan, shell commands, uninstall, completion, verify) |
| `InstallerStepCommandProvider`, `InstallerCommandsExtractor`, `MarkdownCommandExtractor` | `.../services/…`, `.../parsing/…`, `lib/domain_ops/parsing/…` | Extract fenced blocks `bash`/`sh`/`shell`; sort files by name (numeric prefix) |
| `InstallerStepExecutor` | `.../services/installer_step_executor.dart` | precheck → commands → final check; retry on failure; uninstall |
| `ExecutionContext`, `CommandPreparer` | `lib/domain_ops/execution/` | Unified privilege context (`sudo` for system utilities) |
| `CheckResult` / `CheckOutcome` | `lib/domain_ops/execution/check_result.dart` | Three-way check result: `achieved` / `notAchieved` / `checkError` |
| `InstallerParameterService`, `InstallerParameterCatalog`, `PlaceholderResolver` | `.../services/…`, `.../models/…`, `lib/domain_ops/parsing/placeholder_resolver.dart` | Placeholders `<domain>`, `<admin-password>`…: ask user, validate, substitute |
| `InstallerStateStore` | `.../data/installer_state_store.dart` | Persistence: `installer_session_v2_<profileId>` (plan + statuses) |
| `EnvironmentProbeService`, `ServerResearchStore` | `lib/domain_ops/execution/…`, `lib/data/server_research_store.dart` | Deterministic environment facts before and before each step |

## Installer RAG Queries

| What | Query (`question`) | What the server returns |
|---|---|---|
| About (at start/resume) | `about overview what is <Name> purpose links lang=<ru\|en>` (k=1) | `00-about.md` or `00-about.<lang>.md` — in full |
| Plan | `installation plan list of steps` (k=1) | `00-plan.md` — in full |
| Step commands | `shell commands NN- quickstart <title>` (k=4; for step 1 — k=10) | All split files of the step `quickstart/NN-*.md` |
| Step uninstall | `uninstall remove commands for step N: <title>` (k=4) | `quickstart/uninstall/NN-*.md` |
| Completion | `invitation client app Android install link how to connect domain admin login` (k=1) | `quickstart/08-6-client-app.md` |
| Server check | `verify raised server health ports logs checklist` (k=1) | `quickstart/08-7-server-check.md` |

The server for `shell commands NN-` / `commands for step N` queries ignores `k` and returns **all** step files (Flexisip has 2 to 19) — see `sol-agent-server/docs/PROJECT.md`.

## Flow

```
Chat with server → "Install Domain"
  → InstallerScreen: SSH connection + active domain
  → about + 00-plan.md → steps (InstallerPlanParser)
  → plan built → <domain> is asked (once, if not already set)
  → pre-flight: environment facts → ServerResearchStore + "Environment Check" card
  → step ("Run" button):
      1) environment facts are rebuilt and saved
      2) precheck checkCommand in privilege context → achieved → skipped ("already installed")
      3) step commands are re-read from RAG → placeholders → sudo → SSH (idle timeout 300s without output)
      4) command failed → restart ALL RAG commands of the step from the beginning (up to 20 attempts); LLM not called
      5) final check checkCommand in the same context → completed/retried or failed
  → all steps done → session is cleared, "invitation" and "raised server check" are shown
```

Environment facts are saved in `ServerResearchStore` (TTL 5 minutes) and then mixed into the chat prompt — see `docs/RESEARCH_DIAGNOSTICS.md`.

## Step Check: Three States (`CheckResult`)

- `achieved` (exit 0) → step `skipped`; if this is a retry after `failed` — `completed` ("goal check passed, step already done").
- `notAchieved` → step install commands are executed.
- `checkError` → step `failed`, installation **does not start**, LLM is not called. This includes: exit 126/127, `permission denied`, `operation not permitted`, `command not found`, `sudo` requires password/terminal, `cannot connect to the docker daemon`, `could not resolve host`, runner/SSH exception.

After install commands, `_verifyGoal` checks `checkCommand` again: `notAchieved` → `failed` with description (checkCommand is a predicate, it is not "fixed"), `checkError` → `failed`.

## Privileges

- `isRoot` is determined once on the runner: `whoami == root` (logged as `[Installer] isRoot=…`).
- `ExecutionContext.prepare` → `CommandPreparer.withSudoIfNeeded`: if not root and the command starts with a system utility (`apt`, `apt-get`, `systemctl`, `tee`, `chmod`, `chown`, `useradd`…, `docker`, `docker-compose`, `podman`…) and does not contain `sudo` — `sudo ` is prepended.
- precheck, install commands, retry, and final check all go through the **same** `ExecutionContext`.

## Errors and Retries

- Step command failed → `_handleFailure`: commands are re-read from RAG and **the entire set is executed from the beginning**; limit — `kMaxLlmFixAttempts = 20` attempts per step. Exceptions (timeout/SSH break) are treated as command errors (`exitCode=-1`) and also go to retry.
- **LLM does not participate in recovery.** `LlmFixService` / `InstallerLlmFixService`, `AgentPrompts.installerFixPrompt`, and `LlmFixResponseParser` remain in the code as a placeholder, but are not called in the installation flow: the model "improved" verified commands and broke the recipe.
- Status `fixing` is set during retry, `retried` — if the step eventually completed after retries.

## Parameters and Placeholders

- `InstallerParameterCatalog`: aliases (`identity-domain`, `sip-domain`, `admin-host` → `domain`; `password`, `xmobile-admin-password` → `admin-password`), human-readable hints/headers, password fields (name contains `password`), `server-mode` selection: `vps` / `nat`.
- Validation: `server-mode` ∈ {`vps`, `nat`}; `public-ip` — IPv4 or domain; IP parameters — IPv4.
- `public-ip` defaults to `<domain>` (A-record of the domain already points to the server); `private-ip` is asked only in `nat` mode.
- Values live **only in memory** of the process (cache per profile): not written to disk; old `installer_params_v1_<profileId>` are cleaned up on load.
- Unknown placeholders in completion text are replaced with "—".

## Step Statuses and Buttons

`InstallerStepStatus`: `pending`, `running`, `completed`, `failed`, `skipped`, `fixing`, `retried`; `isDone` = `completed | skipped | retried`.

| Status | Buttons |
|---|---|
| `pending` | "Run" |
| `completed` / `retried` / `skipped` | "Update" (force: precheck is skipped, commands are re-read) |
| `failed` | "Retry" + "Skip" |
| any, while step is not running | "Delete" (with confirmation dialog) |

While there is no SSH connection or execution is in progress — step buttons are blocked.

## Persistence and Resume

- `InstallerStateStore` → `SharedPreferences`, key `installer_session_v2_<profileId>`: plan and step statuses (commands — with original placeholders, passwords not written to disk). Old format key `installer_state_*` is deleted.
- On load, interrupted `running`/`fixing` are considered `pending`.
- On resume: step metadata (`title`, `checkCommand`) are updated from fresh documentation; if `checkCommand` changed → `skipped` is reset to `pending`; `completed`/`skipped` are re-checked on the server — if the component is not found (or the check is not executable), the status is reset to `pending` with a warning.
- "Reset Installation" (icon in AppBar) clears the session and parameters and rebuilds the plan.
- When all steps are `isDone` → session is cleared, notifications from `completionText` and `verificationText` are shown.

## Step Uninstall

`uninstallStep`: commands from `quickstart/uninstall/NN-*.md` (RAG query `uninstall remove commands for step N: <title>`), the same privilege context and the same placeholders; before running — a "Delete step N?" dialog. On error — step `failed`; no retries and no LLM.

## HITL

- Step commands in the installer are executed **without** per-command confirmations (`confirmDangerous` returns `true`): the safeguard is a deterministic set from documentation, precheck/verify, and retry limit.
- Confirmations exist for step uninstall and installation reset.

## Server Journal

`ServerActionLogger` writes to `~/.solagent/actions.log` a line
`<UTC-time> | install step N: <title> | <status> | <detail>` (for uninstall — `remove step N: …`). Journaling errors do not break the installation.

## History

- Previously, the installer was an agent prompt (`installerPrompt`) with an LLM loop and HITL on dangerous tools — this scheme no longer exists.
- Why `CheckResult` and `ExecutionContext` appeared — `docs/INSTALLER_ARCHITECTURE_PROBLEM.md`.
- Related documents: `docs/RESEARCH_DIAGNOSTICS.md` (environment facts, agent modes), `sol-agent-server/domains/README.md` (domain RAG contract: `00-plan.md`, `quickstart/`, validator).
