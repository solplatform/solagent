# SolAgent

Universal RAG agent with your own LLM keys. Flutter application (Android/Linux/desktop) that helps install and manage Flexisip SIP/IM nodes and works together with [SolSIP](https://github.com/solplatform/solsips-android).

## Features

- RAG chat over domain documentation (Flexisip quickstart, diagnostics, admin API)
- Server install mode with per-step update/uninstall and RAG-driven verification
- SSH access, agent tools with HITL confirmation, environment research
- Installer source / version: updates from [GitHub Releases](https://github.com/solplatform/solagent/releases/latest)
  - skipped when installed from Google Play or RuStore
  - checked at most once per 12 hours; manual check in Help
  - newer `vX.Y.Z` release tag offers an update dialog

## Build

```bash
flutter pub get
flutter build apk --release
```

Version comes from `pubspec.yaml` (`version: 1.0.2+3`). Release tags use `v<major>.<minor>.<patch>` (e.g. `v1.0.2`).

## Guides

- [Adding a New Tool](docs/TOOLS.md) — how to add tools for the agent
- [Logging](docs/LOGGING.md) — how logging works, log prefixes, debugging "logs not visible"
- [Installer Mode](docs/INSTALLER_MODE.md) — the "Install" button mode: execution vs Q&A, dynamic domain, HITL, error handling

## Related projects

- [SolSIP](https://github.com/solplatform/solsips-android) — SIP softphone for Android
- [SolPlatform](https://solplatform.github.io) — project website

## License

GNU General Public License v3.0 — see [LICENSE](LICENSE).

