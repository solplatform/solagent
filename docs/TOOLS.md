# How to Add a New Tool

## Overview

A **tool** is a Dart class that wraps an SSH command for server administration. Tools are used by the SolPlatform agent (function-calling LLM) to interact with the user's server.

Each tool consists of three parts:

| Layer | File | Purpose |
|-------|------|---------|
| **Definition** | `lib/tools/tool.dart` | Tool class with name, description, JSON schema parameters, danger flag |
| **Execution** | `lib/tools/tool_executor.dart` | `_buildCommand()` switch — maps tool → SSH command string |
| **Prompt** | `lib/prompts/agent_prompts.dart` | `toolDescriptions` map — English description for LLM function-calling |

Tools are **executed on the user's server** via SSH from the Flutter client — not on the backend.

---

## Step 1: Create the Tool Definition

In `lib/tools/tool.dart`, add a new `static final Tool` to the `ToolRegistry` class:

```dart
/// Tool: disk usage
static final Tool disk_usage_tool = Tool(
  name: 'disk_usage',
  description: AgentPrompts.toolDescriptions['disk_usage']!,
  parameters: {
    'type': 'object',
    'properties': {},
  },
  isDangerous: false,
);
```

**Fields:**

| Field | Type | Description |
|-------|------|-------------|
| `name` | `String` | Unique identifier (snake_case). Used in `tool_executor.dart` switch and `toolDescriptions` map |
| `description` | `String` | Looked up from `AgentPrompts.toolDescriptions[name]` — LLM-readable description |
| `parameters` | `Map<String, dynamic>` | JSON Schema (object type) with `properties` and `required` array |
| `isDangerous` | `bool` | `true` = requires HITL (Human-In-The-Loop) confirmation before execution |

Then add your tool to the `all` list:

```dart
class ToolRegistry {
  static final List<Tool> all = [
    read_file_tool,
    write_file_tool,
    systemctl_status_tool,
    systemctl_restart_tool,
    get_logs_tool,
    check_ports_tool,
    validate_config_tool,
    retrieve_knowledge_tool,
    log_action_tool,
    read_actions_log_tool,
    disk_usage_tool,  // ← add here
  ];
}
```

---

## Step 2: Add Execution Logic

In `lib/tools/tool_executor.dart`, add a `case` to the `_buildCommand()` switch:

```dart
String _buildCommand(Tool tool, Map<String, dynamic> parameters) {
  switch (tool.name) {
    // ... existing cases ...

    case 'disk_usage':
      return 'df -h 2>&1';

    default:
      throw ArgumentError('Unknown tool: ${tool.name}');
  }
}
```

**Rules:**

- The command string is sent via SSH to the user's server
- Always redirect stderr: `2>&1` for consistent output capture
- Use `parameters['key'] as String` to extract arguments
- The result is captured as stdout/stderr and returned in `ToolResult`

---

## Step 3: Add Description to Agent Prompts

In `lib/prompts/agent_prompts.dart`, add an entry to `toolDescriptions`:

```dart
static const Map<String, String> toolDescriptions = {
  // ... existing entries ...
  'disk_usage':
      'Show disk space usage in human-readable format (df -h). Safe command.',
};
```

Also add the tool to the `<tools>` section of `systemPrompt`:

```xml
<tools>
- read_file: read a file on the server
- write_file: write a file on the server (DANGEROUS, requires confirmation)
...
- disk_usage: show disk space usage
</tools>
```

**Write the description in English** — it is used by the LLM for function-calling decisions.

---

## Step 4: Add UI Card (Optional)

In `lib/screens/tools/tools_debug_screen.dart`, add a card for manual testing:

```dart
void _initCards() {
  _cards = [
    // ... existing cards ...
    _ToolCardData(
      tool: ToolRegistry.disk_usage_tool,
      controller: TextEditingController(),
      isDangerous: false,
    ),
  ];
}
```

The card will automatically show the tool's `displayName`, argument input field, and execute button. No additional UI code is needed — `_ToolCard` widget handles rendering.

---

## Step 5: Test

1. Run the Flutter app with the server connected via SSH
2. Navigate to **Tools Debug Screen**
3. Find your tool card and press **Execute**
4. Verify:
   - Command executes successfully (green checkmark)
   - Output appears in the card
   - `trajectory.jsonl` logs the action (check `lib/tools/trajectory_logger.dart`)

---

## Complete Example: `disk_usage` Tool

Here's the full code for all five steps:

### 1. `lib/tools/tool.dart` — Tool definition

```dart
static final Tool disk_usage_tool = Tool(
  name: 'disk_usage',
  description: AgentPrompts.toolDescriptions['disk_usage']!,
  parameters: {
    'type': 'object',
    'properties': {},
  },
  isDangerous: false,
);
```

Add to `ToolRegistry.all`:

```dart
static final List<Tool> all = [
  read_file_tool,
  write_file_tool,
  systemctl_status_tool,
  systemctl_restart_tool,
  get_logs_tool,
  check_ports_tool,
  validate_config_tool,
  retrieve_knowledge_tool,
  log_action_tool,
  read_actions_log_tool,
  disk_usage_tool,  // ← new
];
```

### 2. `lib/tools/tool_executor.dart` — Execution logic

```dart
case 'disk_usage':
  return 'df -h 2>&1';
```

### 3. `lib/prompts/agent_prompts.dart` — LLM description

```dart
static const Map<String, String> toolDescriptions = {
  // ... existing ...
  'disk_usage':
      'Show disk space usage in human-readable format (df -h). Safe command.',
};
```

System prompt `<tools>` section:

```xml
- disk_usage: show disk space usage
```

### 4. `lib/screens/tools/tools_debug_screen.dart` — UI card

```dart
_ToolCardData(
  tool: ToolRegistry.disk_usage_tool,
  controller: TextEditingController(),
  isDangerous: false,
),
```

### 5. Test

Open Tools Debug Screen → find "Disk Usage" card → press Execute → verify `df -h` output.

---

## Safety — Dangerous Tools

Tools that modify system state must be marked `isDangerous: true`:

| Tool | Danger | Reason |
|------|--------|--------|
| `write_file` | Yes | Writes arbitrary content to any file on the server |
| `systemctl_restart` | Yes | Stops and restarts a system service, causing downtime |

**HITL (Human-In-The-Loop) enforcement:**

- Dangerous tools show a confirmation dialog before execution
- The dialog displays the exact SSH command that will be run
- User must explicitly approve (FilledButton) or cancel (TextButton)
- HITL decisions are logged to `trajectory.jsonl` via `TrajectoryLogger.logHitlDecision()`
- The agent system prompt includes rule: *"Dangerous commands require user confirmation"*

**When marking a tool as dangerous:**

1. Set `isDangerous: true` in the Tool definition
2. Add `(DANGEROUS, requires confirmation)` to the description in `toolDescriptions`
3. Add the tool to rule 4 in `systemPrompt`'s `<rules>` section
4. Add a warning icon and "DANGEROUS" badge in the UI card (handled automatically by `_ToolCard`)

---

## Architecture Summary

```
Agent (LLM)
    │
    │ function-calling: tool name + parameters
    ▼
ToolRegistry.byName("disk_usage")
    │
    │ Tool(name, description, parameters, isDangerous)
    ▼
ToolExecutor.execute(tool, params)
    │
    │ _buildCommand() → "df -h 2>&1"
    ▼
SshClientService.runCommand("df -h 2>&1")
    │
    │ SSH → server → returns stdout/stderr/exitCode
    ▼
ToolResult { success, output, error, command, exitCode, duration }
    │
    ├─→ TrajectoryLogger.log() → trajectory.jsonl
    └─→ UI card displays result
```
