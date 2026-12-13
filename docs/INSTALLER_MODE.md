# Installer Mode («Установи!»)

## What It Is

Installer mode is an **explicit installation mode** for the agent chat, launched from the `AgentChatScreen` via the **Install** button (play icon in the app bar). It is **not** a Q&A conversation — it is an execution mode where the agent installs a domain (e.g., Flexisip, Asterisk, Nginx) on the server via SSH tools, step by step.

The mode is activated by the `installerPrompt` template in `lib/prompts/agent_prompts.dart`, which replaces the default system prompt with an install-specific instruction set.

## How It Differs From Normal Chat

| Aspect | Normal Chat | Installer Mode |
|---|---|---|
| **Purpose** | Answer questions with text | Execute installation via tools |
| **System Prompt** | `AgentPrompts.systemPrompt` / `systemPromptNoRag` | `AgentPrompts.installerPrompt(domainName, domainValue)` |
| **First Step** | `retrieve_knowledge` → answer from chunks | `retrieve_knowledge` → get plan → **execute** |
| **Tool Execution** | Verify via tools, then answer | Execute tools directly (write_file, systemctl_restart, etc.) |
| **HITL** | Dangerous tools require confirmation | Same — dangerous tools require confirmation |
| **After Step** | N/A (just answers) | Report result after each step |
| **On Failure** | Stop and report | Stop immediately, show error, offer retry/skip |
| **Behavior** | Discuss documentation, provide plans | Do NOT discuss documentation — EXECUTE |
| **Language** | Same as user's message | Same as user's message |

## Where The Prompt Lives

The installer prompt is defined in:

- **File:** `lib/prompts/agent_prompts.dart`
- **Member:** `AgentPrompts.installerPrompt({required String domainName, required String domainValue})`
- **Template:** Uses `{{domainName}}` and `{{domainValue}}` placeholders, replaced at runtime
- **Language:** English only (optimal for LLM function-calling)
- **NOT** in `lib/tools/agent_provider.dart` or `lib/features/chat/chat_service.dart` — those files remain unchanged for installer mode

The prompt is injected via `systemPromptOverride` parameter in `AgentProvider.processQuestionWithServer()`.

## Dynamic Domain

The domain is **not hardcoded**. It comes from the active domain selection in the UI:

1. `ActiveDomainStore` → `getActiveDomainId()` → active domain ID
2. `DomainStore` → `getById(id)` → `Domain` object
3. `Domain.name` → displayed name (e.g., "Flexisip")
4. `Domain.value` → actual value (e.g., "flexisip")

In `AgentChatScreen._runInstaller()`:

```dart
final installerPrompt = AgentPrompts.installerPrompt(
  domainName: domain.name,    // e.g. "Flexisip"
  domainValue: domain.value,  // e.g. "flexisip"
);
```

If no active domain is selected, the Install button is **disabled** (tooltip shows "Select domain").

## HITL (Human-In-The-Loop)

Dangerous tools require user confirmation before execution, both in normal chat and installer mode:

- **Dangerous tools:** `write_file`, `systemctl_restart` — trigger HITL dialog
- **Safe tools:** `systemctl_status`, `check_ports`, `read_file`, `get_logs`, `validate_config` — execute immediately

The HITL mechanism is handled by `HitlManager` in `lib/tools/hitl_manager.dart` and the UI dialog in `AgentChatScreen._buildHitlBar()`.

## Error Handling — Stop On Failure

If any step fails during installation:

1. The agent **stops immediately** — does NOT continue with other steps
2. Shows the error to the user
3. Offers retry or skip option
4. Does NOT blindly continue

This is enforced by:
- The installer prompt (rule 4: "If a step fails — STOP immediately")
- The agent loop loop-breaker (2 consecutive errors → forced stop)
- RAG error handling (RAG failure → immediate stop)

## Flow

```
User taps "Install" button
  ↓
Run _runInstaller(Domain)
  ↓
Retrieve active domain from ActiveDomainStore → DomainStore
  ↓
Build installerPrompt with domainName/domainValue
  ↓
Call AgentProvider.processQuestionWithServer(systemPromptOverride: installerPrompt)
  ↓
Agent loop iteration 1:
  - retrieve_knowledge(domain: "{{domainValue}}", question: "installation plan step by step with commands")
  - Get plan from knowledge base
  ↓
Execute plan step by step:
  - write_file (HITL) → report
  - systemctl_restart (HITL) → report
  - systemctl_status → report
  - check_ports → report
  - validate_config → report
  ↓
After all steps: report success
OR
  ↓
Step fails → STOP, show error, offer retry/skip
```

## Files Changed

| File | Role |
|---|---|
| `lib/prompts/agent_prompts.dart` | `installerPrompt` template with `{{domainName}}`/`{{domainValue}}` |
| `lib/screens/chat/agent_chat_screen.dart` | Install button (play icon), `_runInstaller()` method, domain-aware button state |
| `lib/tools/agent_provider.dart` | `systemPromptOverride` parameter support in `processQuestionWithServer()` |
| `lib/l10n/app_*.arb` | Localization strings for install button tooltip and messages |

## Architecture Decisions

1. **Prompt override, not separate mode** — installer mode uses `systemPromptOverride` to inject a different system prompt, keeping the agent loop code unchanged.
2. **Dynamic domain from UI state** — domain comes from `ActiveDomainStore`/`DomainStore`, not hardcoded, works for any domain (flexisip/asterisk/nginx).
3. **Same HITL mechanism** — dangerous tools require confirmation in both normal and installer mode.
4. **Stop on failure** — agent stops immediately on any tool error, does not continue blindly.
