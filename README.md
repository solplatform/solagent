# sol_agent

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Guides

- [Adding a New Tool](docs/TOOLS.md) — how to add tools for the agent
- [Logging](docs/LOGGING.md) — how logging works, log prefixes, debugging "logs not visible"
- [Installer Mode](docs/INSTALLER_MODE.md) — the "Install" button mode: execution vs Q&A, dynamic domain, HITL, error handling

## Adding a New Tool

Tools are Flutter-side SSH command wrappers used by the agent for server administration. Each tool requires changes in 4 files: tool definition (`lib/tools/tool.dart`), executor (`lib/tools/tool_executor.dart`), prompts (`lib/prompts/agent_prompts.dart`), and optional debug UI (`lib/screens/tools/tools_debug_screen.dart`). Full guide: [docs/TOOLS.md](docs/TOOLS.md).
