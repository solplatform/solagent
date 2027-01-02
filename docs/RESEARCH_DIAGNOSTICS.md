# Environment Research and Diagnostics (Agent Modes)

## What was added

| Component | File | Purpose |
|-----------|------|---------|
| `AgentMode` | `lib/tools/agent_mode.dart` | Modes: `consultant` (chat), `research` (environment research), `diagnostics` (diagnostics) |
| `run_command` | `lib/tools/tool.dart`, `lib/tools/tool_executor.dart` | Universal shell tool (commands executed with closed stdin, non-interactive) |
| Mode prompts | `lib/prompts/agent_prompts.dart` | `systemPrompt`, `researchPrompt`, `diagnosticsPrompt`, `installerFixPrompt` |
| `EnvironmentProbeService` | `lib/domain_ops/execution/environment_probe_service.dart` | Deterministic read-only collection of environment facts in one SSH call |
| `ServerResearchStore` | `lib/data/server_research_store.dart` | Persistent storage of facts and reports per profile (`server_research_v1_<profileId>`) |

## Architecture: "facts + expectations + reasoning"

1. **Environment facts** — `EnvironmentProbeService` collects basic SSH reconnaissance:
   OS/kernel, `whoami/id/sudo`, resources, failed/running systemd units, ports,
   key binaries, docker containers, configs. Result — `EnvironmentFacts`.
2. **Expectations** — RAG domain (`00-research.md`, `00-diagnostics.md`, `00-plan.md`,
   `08-7-server-check.md`). Backend (`sol-agent-server`) returns documents
   deterministically for `research …` / `diagnostics …` queries.
3. **Reasoning** — LLM in chat with `run_command` and other tools; environment facts
   are mixed into the prompt from storage (without blocking the chat).

## Storage and "always in prompt"

`ServerResearchStore` stores in SharedPreferences per server profile id:

- `factsSections` + `factsCollectedAt` — result of deterministic reconnaissance;
- `researchReport` — the last final answer in "Environment Research" mode;
- `diagnosticsReport` — the last final answer in "Diagnostics" mode.

`ServerResearchStore.buildPromptContext(profileId)` assembles a text block
`<environment_facts>…</environment_facts>` + `<last_research_report>` +
`<last_diagnostics_report>`. This block:

- is **always** passed to the agent in `AgentChatScreen` from cache (SharedPreferences)
  via `environmentContext` → added to the system prompt; before calling LLM
  no SSH/RAG analyses are performed (chat is not blocked);
- is passed to the installer's LLM-fix (`InstallerStepExecutor.researchContextLoader`)
  as part of `<diagnostics>`;
- is updated: facts — in the background after chat connection (if TTL expired or facts
  are missing) and in the installer before each step.

### Freshness (data currency)

Data becomes outdated over time, therefore:

- `ServerResearchSnapshot.defaultFactsTtl = 5 minutes`;
- when opening the chat, facts are updated in the background (after SSH connection), not blocking
  message sending and LLM calls;
- `InstallerController.attachRunner` starts pre-flight fact collection, and before
  executing **each installer step**, facts are rebuilt
  (`_refreshEnvironmentFacts`) and saved; in the installer UI, the
  "Environment Check" card is shown;
- stale blocks are marked in the prompt with the attribute `stale="true"`, and to the system
  prompt, an instruction to recheck such facts with tools
  (`run_command`, `systemctl_status`, `get_logs`, `check_ports`, …) is added.

### Context budget (we don't save on prompts)

- environment facts in the prompt — up to 20,000 characters, reports — up to 12,000 characters
  (in the installer — 12,000 / 6,000);
- tool output in history — up to 40,000 characters (head+tail);
- dialog history — last 30 messages of 6,000 characters each;
- `FailureDiagnostics` — up to 6,000 characters, `<diagnostics>` in LLM-fix — up to 16,000,
  failed command output in the fix prompt — up to 12,000;
- iteration limits: consultant — 12, research — 35, diagnostics — 35.

## Agent Loop Behavior (Relaxed Constraints)

- Loop breaker counts only infrastructure errors (`exitCode == null`);
  non-zero exit commands are facts, not "service unavailable".
- Repeated identical tool calls are allowed (up to 3 times), state may have changed.
- RAG error does not terminate the loop — it is returned to the model as a tool result.
- `maxIterations`: consultant — 10, research/diagnostics — 25.
- Function history receives `result`, `stderr`, `exitCode`, `success`
  (long output is truncated: head + tail, 16k characters).
- History of previous moves is passed (last 12 text messages).
- Forced RAG on the 1st iteration — only in `consultant` and does not consume an iteration.

## UI

- There are no standalone "Environment Research" / "Diagnostics" modes in the menu: without a goal
  they are not needed. The goal is **Installation**.
- Environment research is built into the installer: pre-flight "Environment Check"
  card (OS facts/permissions/ports/services/docker), update before each
  step, and passing facts to LLM-fix.
- In chat, environment facts are cached and mixed into the prompt; background update
  occurs after connection, not delaying LLM.
- Install button (▶) in `AgentChatScreen`: if no active domain is selected,
  tap opens domain selection; `Future<Domain?>` is cached in state
  (previously `FutureBuilder` recreated the future on every build and the button "blinked"
  inactive).
- Clearing chat history also clears the saved profile research.

## RAG Backend (`PLACEHOLDER_DEV_PATH/Projects/sol-agent-server`)

> **Important:** domains are independent. A domain may have its own `backendUrl`
> (`Domain.backendUrl`) and its own RAG server with its own documents, not
> related to ours. The client takes the checklist from `domain.backendUrl ??
> SettingsNotifier.effectiveBackendUrl`; if the document is missing or the request
  failed — the checklist is simply not added, modes continue to work
  on environment facts and the `run_command` tool.


- `app/rag/engine.py`: `RESEARCH_QUERY_RE` → `00-research.md`,
  `DIAGNOSTICS_QUERY_RE` → `00-diagnostics.md` (checked before `about/plan`).
- A separate deterministic route `ADMIN_LOGIN_QUERY_RE` (checked before
  `DIAGNOSTICS_QUERY_RE`): questions about `admin` login/password ("can't log in as admin,
  wrong login or password", "reset admin password") return `00-diagnostics.md`
  + `quickstart/06-3b-admin-user.md` (checking the `accounts` line and SQL-upsert of password).
- `isKnowledgeQuestion()` (`lib/tools/agent_provider.dart`) — in `consultant` chat on the 1st
  iteration, forcibly calls `retrieve_knowledge` not only for how-to/installation,
  but also for symptoms/errors ("can't", "not working", "password", "login", "401/403/404",
  "diagnos"/"troubleshoot"): otherwise the model randomly tries commands and hits the limit
  of iterations without ever contacting RAG.
- Domain documents: `domains/<name>/00-research.md`, `00-diagnostics.md`
  (≤600 characters — requirement of the validator `scripts/check_domain_docs.py`).
- After document changes: `python scripts/check_domain_docs.py` and
  `python scripts/index_domain.py --domain <name>` (re-indexing).
