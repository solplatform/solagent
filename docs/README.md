# SolAgent — Flutter Frontend

## Description

SolAgent is a cross-platform Flutter app for interacting with a RAG agent.
Users connect their own LLM key (OpenAI, Grok, OpenRouter, and any other
OpenAI-compatible API) and ask questions about domain documents.

## Architecture

```
sol_agent/
├── lib/
│   ├── main.dart                     # Entry point
│   ├── app.dart                      # MaterialApp + Router
│   ├── core/
│   │   ├── theme/
│   │   │   ├── app_theme.dart        # Light/Dark themes (FlexColorScheme)
│   │   │   ├── theme_provider.dart   # StateNotifier for theme
│   │   │   └── locale_provider.dart  # StateNotifier for language
│   │   ├── localization/
│   │   │   └── app_localizations.dart # LocalizationsDelegate + AppLocalizations
│   │   ├── router/
│   │   │   └── app_router.dart       # GoRouter: /settings, /chat
│   │   └── network/
│   │       ├── api_provider.dart     # Dio for LLM providers (SSL hack for Sber)
│   │       └── secure_storage_provider.dart  # ISecureStorage + FlutterSecureStorage
│   ├── features/
│   │   ├── settings/
│   │   │   ├── settings_screen.dart   # Settings screen
│   │   │   └── settings_provider.dart # State for settings (apiKey, model, domain, backendUrl, useRetrieval)
│   │   └── chat/
│   │       ├── chat_screen.dart       # Chat screen
│   │       ├── chat_provider.dart     # StateNotifier: ChatState, ChatNotifier
│   │       ├── chat_service.dart      # HTTP calls to LLM providers
│   │       └── backend_service.dart   # HTTP calls to SolAgent backend (retrieval)
├── assets/
│   └── translations/
│       ├── en.json                    # English translations
│       └── ru.json                    # Russian translations
├── linux/                             # Linux Desktop
├── windows/                           # Windows Desktop
├── android/                           # Android
└── ios/                               # iOS
```

## Tech Stack

| Component | Technology |
|-----------|-----------|
| State management | Riverpod |
| Navigation | go_router |
| HTTP client | Dio |
| Key storage | flutter_secure_storage |
| Settings | shared_preferences |
| Themes | flex_color_scheme |

## Screens

### SettingsScreen

- **API Key** — secure storage, show/hide
- **Model** — text field with chips (default: `GigaChat-2-Max`)
- **Domain** — text field (default: `flexisip`)
- **Backend URL** — read-only, shown automatically: `http://localhost:8000 (debug)` or `https://api.solplatform.pro (release)`
- **Use Knowledge Base (RAG)** — toggle (enabled by default)
- **Theme** — System / Light / Dark (SegmentedButton)
- **Language** — English / Russian (SegmentedButton)
- **Save** — saves all settings
- **Test Connection** — checks connection to backend (effective URL)
- **Go to Chat** — navigates to chat

### ChatScreen

- Message list
- Input field with send button
- Settings button in AppBar
- File attachment (.txt, .md, .pdf) — text inserted into LLM prompt (fallback, not RAG)

**Message Sending:**

Two modes (toggle in Settings — "Use Knowledge Base (RAG)"):

#### RAG Mode (useRetrieval = true, default)

1. Client calls `POST $backendUrl/api/chat` with body `{"domain": domain, "question": question, "k": 4}`
2. Backend returns `{"domain": str, "chunks": [{"text", "source", "score"}]}`
3. Client builds the prompt:
   ```
   Context from knowledge base:
   <chunk1 text>

   ---

   <chunk2 text>
   ...

   Question: <user question>
   ```
4. Prompt is sent to the LLM provider (directly, via `chat_service.dart`)

#### Direct Mode (useRetrieval = false)

Client sends the question directly to the LLM provider (as before).

#### Fallback

If the backend is unavailable (timeout, connection error) — automatically falls back to direct LLM mode with a UI notification.

**File Attachment:**

Files (.txt, .md, .pdf) are read by the client and inserted into the LLM prompt as text. This is **not RAG** — the file is not sent to the backend.

> For RAG document indexing, upload them to the server via `scripts/index_domain.py`.

---

### LLM Providers

| Provider | baseUrl | chatEndpoint | Auth | Models |
|----------|---------|--------------|------|--------|
| **GigaChat** | `https://api.giga.chat/v1` | `/chat/completions` | `Authorization: <key>` (no Bearer) | GigaChat-2-Lite, GigaChat-2-Max, GigaChat-2-Pro, GigaChat-3-Ultra |
| **OpenAI** | `https://api.openai.com/v1` | `/chat/completions` | `Authorization: Bearer <key>` | gpt-4o-mini, gpt-4o, gpt-4-turbo, gpt-4, gpt-3.5-turbo, o1, o1-mini, o1-preview, o3-mini, claude-sonnet-4-0 |
| **DeepSeek** | `https://api.deepseek.com/v1` | `/chat/completions` | `Authorization: Bearer <key>` | deepseek-flash, deepseek-v4-pro |
| **Grok (xAI)** | `https://api.x.ai/v1` | `/chat/completions` | `Authorization: Bearer <key>` | grok-4.7, grok-4.20, grok-4.3, grok-build-0.1 |
| **OpenRouter** | `https://openrouter.ai/api/v1` | `/chat/completions` | `Authorization: Bearer <key>` | anthropic/claude-sonnet-4-0, anthropic/claude-3.5-sonnet, openai/gpt-6.2-astra, google/gemini-pro-1.5, deepseek/deepseek-flash |

**GigaChat Authorization:**
- Token endpoint: `POST https://ngw.devices.sberbank.ru:9443/api/v2/oauth`
- Body: `scope=GIGACHAT_API_PERS` (individuals) or `GIGACHAT_API_B2B` (organizations)
- Header: `Authorization: <key_from_cabinet>` (no Bearer)
- Response: `{ "access_token": "<token>", "expires_at": <timestamp> }`
- Token is valid for 30 minutes

**SSL Certificates:**
For Sber/GigaChat domains (`api.giga.chat`, `ngw.devices.sberbank.ru`), SSL verification is disabled via `badCertificateCallback`. For other providers (OpenAI, Grok, etc.) — strict certificate verification is used.

**Models endpoint:**
```
GET https://api.giga.chat/v1/models
Authorization: <key_from_cabinet>
```
Response: `{ "data": [{ "id": "GigaChat-2-Max", ... }, ...] }`
POST $baseUrl/api/chat
```

where `baseUrl` is taken from the selected provider settings:

| Provider | baseUrl |
|----------|---------|
| GigaChat | `https://gigachat.devices.sberbank.ru/api/v1` |
| OpenAI | `https://api.openai.com/v1` |
| DeepSeek | `https://api.deepseek.com/v1` |
| Grok | `https://api.x.ai/v1` |
| OpenRouter | `https://openrouter.ai/v1` |

Request body:
```json
{
  "message": "<user text>",
  "domain": "<domain from settings>",
  "api_key": "<API Key from secure storage>",
  "model": "<model from settings>"
}
```

Response expected:
```json
{
  "answer": "<LLM response>",
  "domain": "<domain>"
}
```

## Localization

### Approach

Official Flutter `gen_l10n` with ARB files is used. Generation via `flutter gen-l10n` creates a type-safe `AppLocalizations` class with getters for each key.

### Structure

| File | Purpose |
|------|---------|
| `l10n.yaml` | gen_l10n configuration (arb-dir, template-arb-file, output) |
| `lib/l10n/app_en.arb` | English translations (template) |
| `lib/l10n/app_ru.arb` | Russian translations |
| `.dart_tool/flutter_gen/gen_l10n/app_localizations*.dart` | Generated files (not committed) |

### Usage

1. **In `MaterialApp.router`** add the delegate:
```dart
localizationsDelegates: const [
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
],
supportedLocales: AppLocalizations.supportedLocales,
locale: appLocale,
```

2. **Get translations in a widget**:
```dart
final l10n = AppLocalizations.of(context);
Text(l10n.settings)  // "Settings" or "Настройки"
```

3. **Add a new translation**:
   - Add a key to `app_en.arb` and `app_ru.arb`
   - Run `flutter gen-l10n`
   - Use `l10n.newKey` in code

### SSH module: errors via enum code

The SSH module does not use English strings in exceptions for UI. Instead:

- `SshErrorCode` — enum with error codes (`hostKeyNotTrusted`, `connectionFailed`, `authFailed`, `keyNotFound`, `external`)
- Exceptions (`SshConnectionException`, `SshKeyStorageException`, `HostKeyStoreException`) contain `code` and optional `rawMessage`
- UI layer maps `code` to an `AppLocalizations` key
- For `SshErrorCode.external` — `rawMessage` is shown as-is (without translation)

### Language Switching

Language is stored in `SharedPreferences` and managed via `localeProvider`:
```dart
ref.read(localeProvider.notifier).setLocale(const Locale('ru'));
```

When changing the language, the app does not restart — translations are loaded dynamically via `Localizations.of()`.

## Installing Flutter

Flutter SDK is installed at `/opt/flutter`.

### PATH Setup

Add to `~/.bashrc`:
```bash
echo 'export PATH="/opt/flutter/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

Verify:
```bash
flutter --version
```

### Linux Desktop toolchain

Installed: clang, cmake, ninja-build, pkg-config, libgtk-3-dev, liblzma-dev

### Windows Desktop toolchain

> Full step-by-step guide (for humans and AI agents, with checklist and common errors):
> [`docs/BUILD_WINDOWS.md`](BUILD_WINDOWS.md).

On a Windows machine you need:

- **Visual Studio 2022** with workload **"Desktop development with C++"** (MSVC v143 + Windows 10/11 SDK);
- **Developer Mode** (Settings → System → For developers) — Flutter creates symlinks for plugins
  (`windows/flutter/ephemeral/.plugin_symlinks`); without it, `flutter run/build windows` requires running as administrator;
- `flutter doctor -v` should show `Visual Studio - develop for Windows apps`.

The `windows/` directory is also generated on Linux (`flutter create --platforms=windows .`), but **building is only possible on Windows** — the CMake/MSVC toolchain is not available on Linux/macOS.

## Running

### Linux Desktop

```bash
cd PLACEHOLDER_DEV_PATH/Projects/sol_agent
flutter run -d linux
```

**Launch flags:**
- `--dart-define=OPEN_SETTINGS=true` — open settings screen immediately (for testing)

```bash
flutter run -d linux --dart-define=OPEN_SETTINGS=true
```

### Windows Desktop

```bash
flutter pub get
flutter run -d windows
```

Same flags as on Linux:

```bash
flutter run -d windows --dart-define=OPEN_SETTINGS=true
```

Windows platform specifics:

- **SSH** — same `dartssh2`, no external binaries needed; local keys are taken from
  `%USERPROFILE%\.ssh\id_*` (`LocalSshKeysLoader`: on Windows, `USERPROFILE` takes priority over `HOME` —
  in Git Bash, `HOME` may be in MSYS format `/c/Users/<user>`).
- **Device ID** — `DeviceInfoPlugin().windowsInfo.computerName` (branch already exists in `DeviceIdManager`).
- **Secrets** (`flutter_secure_storage_windows 3.1.2`) — values are encrypted with AES-GCM and stored as
  `*.secure` files in `%APPDATA%\SolPlatform\SolAgent\`, the AES key is stored in Windows Credential Manager
  (tied to the Windows account). The directory is built from the `CompanyName`/`ProductName` resource
  of `sol_agent.exe` (`windows/runner/Runner.rc`) — **do not change these after release**, otherwise users
  will lose saved keys (SSH keys, `HostKeyStore`).
- **App version** (`package_info_plus`) is read from the `sol_agent.exe` resource — `FLUTTER_VERSION`
  in `Runner.rc` is populated by CMake from `pubspec.yaml`, so update checking compares the correct SemVer.
- **Files/links** — `file_selector_windows` (PDF selection) and `url_launcher_windows`.

### Important Implementation Details

**Reading `dart-define` in `main.dart`:**
`String.fromEnvironment` requires `const` — otherwise the flag is not read:
```dart
const rawDefine = String.fromEnvironment('OPEN_SETTINGS');
const openSettings = rawDefine == 'true';
```

**Navigation at startup:**
The router is created in `App`'s `initState` with `initialLocation` based on the flag:
```dart
// app.dart — initState
_router = AppRouter.create(openSettings: widget.openSettings);

// app_router.dart — статический метод
static GoRouter create({bool openSettings = false}) {
  return GoRouter(
    initialLocation: openSettings ? '/settings' : '/',
    routes: [...],
  );
}
```

**ref.listen in Riverpod 2.x:**
`ref.listen` can only be used in the `build` method of `ConsumerWidget`, not in `initState`. Move from `initState` to `build`:
```dart
@override
Widget build(BuildContext context) {
  ref.listen<Settings>(settingsProvider, (prev, next) {
    // обработка изменений
  });
  // ...
}
```

**Settings form — draft until Save is pressed:**
API Key, model, domain fields are local `TextEditingController`s in `SettingsScreen`. They are initialized in `initState` from `ref.read(settingsProvider)` and **never synchronized back to state**.

| Action | When saved |
|----------|-------------------|
| Text input in fields | Never |
| Provider change | Never (state only) |
| Pressing **Save** | Everything is written to SharedPreferences + SecureStorage |

The Save button is active only when the form is "dirty" (`_isDirty = true`).

**Secure Storage:**
API Key is stored in `flutter_secure_storage` (cryptographically protected OS storage).
- `SecureStorage` — production implementation via `FlutterSecureStorage`
- `TestSecureStorage` — test implementation via `Map` (overridden in tests via `secureStorageProvider.overrideWith`)
- In production, `secureStorageProvider` returns `SecureStorage`, in tests — `TestSecureStorage`
- All methods are wrapped in `try/catch` for resilience to OS failures

Hot keys:
- `r` — hot reload
- `R` — full restart
- `q` — quit

### Building Release

```bash
flutter build linux --release
```

Binary: `build/linux/x64/release/bundle/sol_agent`

#### Windows

```bash
flutter build windows --release
```

Distribution directory: `build\windows\x64\runner\Release\` (`sol_agent.exe` + `data\` + plugin DLLs;
`file_selector_windows_plugin.dll`, `flutter_secure_storage_windows_plugin.dll`, `url_launcher_windows_plugin.dll`).
For distribution to users, the directory is packaged as a zip — `sol_agent.exe` without adjacent files will not run.

### Android

```bash
flutter run -d android
```

## Backend

The server part (Python/FastAPI + RAG) is deployed at `PLACEHOLDER_PROD_SERVER`. The backend source code is in a separate repository `PLACEHOLDER_DEV_PATH/Projects/sol-agent-server/`.

### Client API

**POST `/api/chat`** — retrieval request

Body:
```json
{
  "domain": "flexisip",
  "question": "Какие документы по домену flexisip?",
  "k": 4
}
```

Response:
```json
{
  "domain": "flexisip",
  "chunks": [
    {
      "text": "document fragment text",
      "source": "filename.pdf",
      "score": 0.95
    }
  ]
}
```

**GET `/api/health`** — health-check

Response: `200 OK`

### Client-Backend Integration

The client calls the backend via `BackendService` (`lib/features/chat/backend_service.dart`):
- `POST $backendUrl/api/chat` → retrieval chunks
- `GET $backendUrl/api/health` → connection check ("Test Connection" button in settings)

**URL is determined automatically by build mode (no custom input):**

| Mode | URL | When to use |
|-------|-----|-------------------|
| `kDebugMode` (debug) | `http://localhost:8000` | `flutter run` — local development |
| `kReleaseMode` (release) | `https://api.solplatform.pro` | `flutter build linux --release` — production |

> **For production — build release, URL will be prod. For development — debug, URL will be localhost.**

### Document Indexing

Documents are uploaded to the server via backend scripts:
```bash
# Example (see sol_agent_backend/scripts/)
python scripts/index_domain.py --domain flexisip --path /path/to/docs
```

> **Important:** files attached via the frontend are NOT sent to the backend — they are inserted directly into the LLM prompt. For RAG indexing, use `scripts/index_domain.py`.

### Agent in Chat with Server (KB-first)

- `AgentChatScreen` → `AgentProvider` (`consultant` mode, iteration limit 12).
- On the 1st iteration, `retrieve_knowledge` is called **forcibly** (without consuming an iteration) if
  `isKnowledgeQuestion(question)` (`lib/tools/agent_provider.dart`) — how-to/install/configure
  **or symptom/error** ("can't", "not working", "password", "login", "401/403/404",
  "diagnos"/"troubleshoot"). Without this, the model would randomly try commands and hit
  "Agent iteration limit exceeded" without ever contacting RAG.
- Questions about `admin` login/password are deterministically answered by the backend: `00-diagnostics.md`
  (checking `accounts` line/hash, fix, curl check `/v1/admin/login`)
  + `quickstart/06-3b-admin-user.md` (SQL-upsert of password).
- In the prompt (`AgentPrompts.systemPrompt`), the rule: when a problem/error occurs, FIRST
  call `retrieve_knowledge` with a symptom formulation, then verify facts on the server and
  apply the recipe from the knowledge base; placeholders (`<domain>`, `<admin-password>`)
  should be asked via `request_user_input`, not executed as-is.
- More details: [RESEARCH_DIAGNOSTICS.md](RESEARCH_DIAGNOSTICS.md).

## SSH Module

### Key Generation

The client generates Ed25519 key pairs locally via `pinenacl` (`lib/ssh/key_generator.dart`). The private key is formatted via `OpenSSHEd25519KeyPair.toPem()` from dartssh2 — guarantees 100% parser compatibility.

- **Private key** — stored in `flutter_secure_storage` (cryptographic OS storage). Never logged, never leaves the device.
- **Public key** — the user copies it and adds it manually to `~/.ssh/authorized_keys` on the target server.
- **pinenacl** — deliberate choice for Ed25519: native implementation of Curve25519/Ed25519, no external dependencies, works on all platforms.

### Storage

`SshKeyStorage` (`lib/ssh/key_storage.dart`) wraps `flutter_secure_storage`:
- `savePrivateKey(id, pem)` — encrypts and saves the private key
- `readPrivateKey(id)` — reads the decrypted key
- `deletePrivateKey(id)` — deletes the key
- `listKeyIds()` — list of identifiers

### Server Profile Storage

`ServerProfileStore` (`lib/data/server_profile_store.dart`) stores server profiles in `shared_preferences`:
- One key `server_profiles` = JSON array
- `loadAll()` → `List<ServerProfile>`
- `save(ServerProfile)` — adds or updates by id
- `delete(String id)` — deletes by id
- `clear()` — deletes all profiles

**Important:** private keys are NOT stored in profiles — only `keyId` (reference to secure storage).

### Connection and Terminal

`SshClientService` (`lib/ssh/ssh_client_service.dart`) uses `dartssh2`:
- `connect(profile, privateKeyPem, onUnknownHostKey)` — connect with host key verification
- `disconnect()` — disconnect
- `runCommand(cmd)` → `SshCommandResult` — execute command (preparation for Phase 4)
- `shell(cols, rows)` → `SSHSession` — interactive shell session for terminal

**Host key verification:**
1. On first connection, requests fingerprint from the user via `onUnknownHostKey` callback
2. On trust, saves fingerprint to `HostKeyStore` (secure storage, key `hostkey:host:port`)
3. On reconnection, compares with the saved one
4. On mismatch — throws `SshConnectionException(code: hostKeyMismatch)`
5. Private key is read from secure storage into memory only for the session duration and best-effort cleared on `dispose()`

### Terminal Screen

`ServerTerminalScreen` (`lib/screens/servers/server_terminal_screen.dart`) — StatefulWidget:
- Accepts `ServerProfile`, `SshKeyStorage`, `HostKeyStore` via constructor
- In `initState`, reads private key → connects via `SshClientService`
- On unknown host, shows `AlertDialog` with fingerprint (localized)
- On success, opens `shell()` → renders `xterm` `Terminal` + `TerminalView`
- `session.stdout` → `Terminal.write()`
- `Terminal.onOutput` → `session.stdin.add()`
- AppBar shows status (terminalConnecting/Connected/Disconnected/Error) + disconnect/retry buttons
- In `dispose`, closes session and client, clears the key string

### Error Localization

The SSH module does not use English strings in exceptions for UI:
- `SshErrorCode` — enum (`hostKeyNotTrusted`, `hostKeyMismatch`, `connectionFailed`, `authFailed`, `keyNotFound`, `external`)
- Exceptions (`SshConnectionException`, `SshKeyStorageException`, `HostKeyStoreException`, `ServerProfileStoreException`) contain `code` + optional `rawMessage`
- UI layer maps `code` to an `AppLocalizations` key
- `SshErrorCode.external` — `rawMessage` is shown as-is (without translation)

### SSH Key Bootstrap via Password

The `SshBootstrapService` (`lib/ssh/ssh_bootstrap_service.dart`) automates SSH key installation on the server when only the password is known.

**Algorithm:**

1. The app connects to the server via password using `SSHClient` from dartssh2:
   `onPasswordRequest: () => password` and `onUserInfoRequest: (r) => List.filled(r.prompts.length, password)`
   (the second is needed for servers that offer only `keyboard-interactive`/PAM instead of `password`)
   — **pure Dart, no external binaries**, so it works the same on Android/iOS/Linux/macOS.
2. Over this connection, a remote POSIX sh command is executed
   (`buildAuthorizedKeysCommand`), idempotently placing the public key in `~/.ssh/authorized_keys`:
   - `umask 077`, creates `~/.ssh` (700) and `authorized_keys` (600)
   - Removes old keys with the same comment (`solagent@<deviceId>`) — when reinstalling the key,
     the old public key of this device does not accumulate
   - If the key is not yet present (`grep -qxF`) — appends the line with a correct line break,
     even if the file did not end with `\n`
   - Other keys (of other devices/users) are not touched
   - `authorized_keys` replacement is atomic: temp file in `~/.ssh` + `mv`
3. The password client is closed; the app connects with a new `SSHClient` (dartssh2)
   with the generated Ed25519 key and verifies login by key
4. If key login is successful — bootstrap is complete
5. If key login fails — `bootstrapVerifyFailed` error, the profile is **not saved**

> **Why not `ssh-copy-id`:** `ssh-copy-id` does not read stdin and always installs
> the local `~/.ssh/id*.pub` (or keys from `ssh-agent`), ignoring the passed key.
> Therefore, the key is placed only via a remote command through `SSHClient.execute()`.

**Security:**

- The password is **not written to disk** and not saved to storage; it lives only in memory
  of the process during the session: `SshSessionPasswordCache` (`lib/ssh/ssh_session_password_cache.dart`)
  remembers the password for retry attempts (network error / server was off), and
  `SshSessionAddServerDraft` — a draft of the last "Add server" dialog (including password),
  so after an error, you don't have to enter everything again. Restarting the app clears everything.
- In `onPasswordRequest`, dartssh2 passes the password only during connection and does not log it
- The public key and other arguments of the remote command are escaped (`quoteShellArg`)
- Host key is checked/saved via `HostKeyStore` (on change — updated,
  as in `SshClientService.connect`)
- Private key is saved to `flutter_secure_storage` as usual

**Result and Error Handling:**

`SshBootstrapService.installKey()` returns `SshBootstrapResult`, not throwing exceptions:

| `SshErrorCode` | When | UI message |
|----------------|-------|--------------|
| `bootstrapAuthFailed` | Wrong password, password locked (`passwd -S` → `L`) or server does not accept password (`SSHAuthFailError`) | "Authentication error. Check the password and try again." |
| `bootstrapVerifyFailed` | Key login failed (`SSHAuthFailError`/`SSHError` at verification step) | "Key login verification failed. The key may have been installed incorrectly." |
| `bootstrapFailed` | Network/DNS/timeout/write error to `authorized_keys` (`exitCode != 0`) | "Failed to install key" + rawMessage |

Important: dartssh2 throws `SSHError` objects (e.g., `SSHAuthFailError`), which are not
`Exception` — therefore, the service uses explicit `on SSHAuthFailError` / `on SSHError` and a general `catch`.

On error, the private key is deleted from secure storage to avoid clutter. The profile is **not saved** — the user can try again with a different password.

**Environment Requirements:**

- External binaries (`sshpass`, `ssh`) are **not required** — everything is on dartssh2 (pure Dart).
- Works on Android, iOS, Linux/macOS desktop.

**Pitfalls and Lessons (for the future):**

1. **`ssh-copy-id` does NOT read stdin.** The script chooses the key itself:
   `DEFAULT_PUB_ID_FILE=$(ls -t "$HOME"/.ssh/id*.pub | head -n 1)` (or `ssh-add -L`, if
   `SSH_AUTH_SOCK` is present), and with `-f` it just does `cat "$PUB_ID_FILE"`. Therefore,
   `echo '<pubkey>' | sshpass -p ... ssh-copy-id -f user@host` completes with `exitCode=0` and
   `Number of key(s) added: 1`, but installs **the wrong local key** (`~/.ssh/id_*.pub`).
   Log symptom: `stderr: INFO: Source of key(s) to be installed: "/home/<user>/.ssh/id_*.pub"`.
   Conclusion: never use `ssh-copy-id` to pass a key via pipe — only `ssh` +
   remote command (see `buildAuthorizedKeysCommand`).
2. **dartssh2 throws `SSHError` objects, not `Exception`.** `SSHAuthFailError`, `SSHHostkeyError`
   and others implement `SSHError` (`abstract class SSHError {}`), but NOT `Exception`. Therefore,
   `on Exception catch (e)` does not catch them — the error escapes and in `ServerKeyService` ends up
   in the general `catch (e)` → `SshErrorCode.external`. Explicit `on SSHAuthFailError` /
   `on SSHError` and a general `catch (e)` are needed; otherwise, Step verify always gives `external` instead of
   `bootstrapVerifyFailed`.
3. **`$HOME` in single quotes is not expanded.** `ssh-keygen -f '$HOME/.ssh/known_hosts'`
   in bash looks for the literal file `$HOME/.ssh/known_hosts` and fails silently (especially with
   `2>/dev/null || true`). If cleaning `known_hosts` — only use `"$HOME/..."`; in bootstrap this
   is not needed, since `ssh` goes with `UserKnownHostsFile=/dev/null`, and key verification is via `HostKeyStore`.
4. **Do not use `sshpass`/`Process.run` for bootstrap.** There was an attempt (commit 6bce7da)
   running `sshpass -e ssh`: this worked on desktop, but on Android there is no `sshpass`, `ssh`, or `sh`,
   and `Process.run` is not available on web — on the phone, key installation failed with "sshpass not installed".
   Therefore, bootstrap is back on dartssh2 (`onPasswordRequest`) + remote sh command.
   If sshpass is ever needed on desktop — only as a fallback with a check for
   `Platform.isLinux`/binary presence, and with `-e` (`SSHPASS`), not `-p` (password visible in `ps`).
5. **dartssh2 2.11: the server may not support the `password` method.** For example, OpenSSH 10.2
   (Ubuntu) with `PasswordAuthentication no` offers `publickey,keyboard-interactive`
   (PAM password prompt). With only `onPasswordRequest`, dartssh2 tries `password`, gets rejected
   and fails with `SSHAuthFailError(All authentication methods failed)`. Both
   callbacks must be provided: `onPasswordRequest` AND `onUserInfoRequest` (answers passwords to
   keyboard-interactive prompts). Check server methods without password:
   `ssh -v -o BatchMode=yes -o PreferredAuthentications=none user@host true 2>&1 | grep 'that can continue'`.
   Also, dartssh2 ignores the list of allowed methods from `SSH_Message_Userauth_Failure`
   and on failure always returns `SSHAuthFailError('All authentication methods failed')`,
   so a wrong password and password authentication disabled cannot be distinguished — both give
   `bootstrapAuthFailed`; `bootstrapServerNoPasswordAuth` is never set in practice.
   In `SshClientService.connectWithPassword` (needed for NOPASSWD), both callbacks are also set.
6. **The "Retry" button in the bootstrap error dialog really retries the attempt** —
   the password is taken from the in-memory session cache `SshSessionPasswordCache` (for add-flow —
   from the dialog result/cache), for reinstall — a repeated call to `_runReinstall`.
7. **`SocketException` prints the local (ephemeral) port, not the target.** In Dart VM
   (`sdk/lib/_internal/vm/bin/socket_patch.dart`, `reportError` → `localPort`) on connection timeout,
   the message shows something like `port = 45462` with a real target port of 22.
   Don't be alarmed: `classifyBootstrapError` shows an explicit `host:port` of the profile in the message and
   strips `, port = N` from the `SocketException` text (`_sanitizeSocketError`).
8. **How to diagnose:** look in `debug.log` for lines `[Bootstrap] _installKeyViaPassword`,
   `password auth OK`, `remote install exitCode=... stdout=... stderr=...`,
   `key install FAILED: code=...` and `[ServersScreen] _showBootstrapError START errorCode=...`;
   verify the key that actually reached the server by the comment `solagent@<deviceId>`
   in `~/.ssh/authorized_keys`.
9. **Yandex Cloud:** VM may be stopped (cheap tier/auto-stop) → port 22 times out
   from both laptop and phone (and the phone's local port shows in `SocketException`);
   on fresh Ubuntu, OpenSSH 10.2 offers `publickey,keyboard-interactive` instead of `password`;
   IP may change after stop/start if not reserved; Security Group with ingress TCP 22 is needed.
   Detailed checklist and verification commands — in [YANDEX_CLOUD.md](YANDEX_CLOUD.md).
10. **Locked password = `SSHAuthFailError`, and desktop masks it with a fallback.**
    On fresh VMs (Yandex Cloud / cloud-init `lock_passwd: true`), `/etc/shadow` has a hash with
    prefix `!`, `passwd -S <user>` → `L`, and PAM rejects any password
    (`pam_unix(sshd:auth): authentication failure` in `auth.log`, no
    `Accepted keyboard-interactive/pam`). Unlock: `sudo passwd -u <user>`
    (password remains the same) or `sudo passwd <user>`.
    On Linux/macOS desktop, after `bootstrapAuthFailed`, step 1b is triggered — installation
    with local key `~/.ssh/id_*`, so "works on Linux app but not on phone" — this is not about the app, but about the locked password (on Android/iOS
    there are no local `~/.ssh`). Log symptom: `[Bootstrap] Step 1b: install public key via
    local SSH keys`, `[Bootstrap] key install (local key) SUCCESS`.
    The `bootstrapAuthFailed` message and help (ⓘ) now directly suggest
    `passwd -S` / `sudo passwd -u`.

**UI (ServersScreen):**

- When adding a server, there is a "Server Password" field and a checkbox "Generate key and install on server"
- If the checkbox is off — the old manual path works (key generation, copying public key, user manually adds to authorized_keys)
- If the checkbox is on — `SshBootstrapService.installKey()` is called, and only on success is the profile saved
- The profile's popup menu has a "Reinstall key" item — generates a new key, calls bootstrap, updates `keyId` in the profile

**When bootstrap is impossible:**

- Server where both `PasswordAuthentication` and `keyboard-interactive`/PAM are disabled (common case — `AuthenticationMethods publickey`) — use the manual path
- Server with key authentication without root password — use the manual path
- Server behind NAT/firewall without port forwarding — check the network

**Manual path (alternative):**

1. Click "Generate SSH key" → copy public key
2. Add the key to `~/.ssh/authorized_keys` on the server manually:
   ```bash
   echo "ssh-ed25519 AAAA... solagent@..." >> ~/.ssh/authorized_keys
   chmod 600 ~/.ssh/authorized_keys
   ```
3. Save the profile in the app — the terminal will connect by key

---

### How to Check UI (happy-path)

Launch: `flutter run -d linux`

1. **Navigate to the "Servers" screen:**
   - On the main chat screen, press the `Icons.terminal` icon in the AppBar (first button on the right)
   - The "Servers" screen will open with an empty list and FAB "+ Add server"

2. **Adding a server:**
   - Press FAB (key) → a dialog with Label / Host / Port / Username fields will appear
   - Fill in: host=`localhost`, port=`2222`, username=`<your_login>`, label=`Test`
   - Press "Done" → profile saved in `shared_preferences`, appears in the list

3. **Opening the terminal:**
   - In the server row, press the `Icons.terminal` icon → `ServerTerminalScreen` will open
   - Status: `Connecting...` → if host is unavailable: `Terminal error` + Retry button
   - If sshd is available: `Connected` → xterm-terminal, command input
   - The `←` (back) button in AppBar returns to the server list

4. **Disconnecting:**
   - At status `Connected` — the `exit_to_app` button in AppBar → disconnect → status `Disconnected`

5. **Deleting a server:**
   - In the server row, press `delete_outline` → confirmation dialog → deletion from list and storage

> **For a real connection**, you need sshd on the target host with the public key in `~/.ssh/authorized_keys`.
> Local test: see the "Local sshd for testing" section below.

### iOS: NSLocalNetworkUsageDescription

On iOS, permission to use the local network for SSH connections is required:
- `ios/Runner/Info.plist` — key `NSLocalNetworkUsageDescription`
- `ios/Runner/en.lproj/InfoPlist.strings` — English translation
- `ios/Runner/ru.lproj/InfoPlist.strings` — Russian translation

### Local sshd for Testing

To test SSH connection on Linux:

1. **Install openssh-server:**
```bash
sudo apt install openssh-server
```

2. **Run a separate instance on port 2222** (without touching the system sshd):
```bash
# Create a temporary config
cat > /tmp/sshd_test.conf << 'EOF'
Port 2222
PermitRootLogin yes
PasswordAuthentication no
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
EOF

# Start it
sudo /usr/sbin/sshd -f /tmp/sshd_test.conf
```

3. **Generate a key via the app:**
- Open SolAgent → Servers → + → Generate SSH key
- Copy the public key

4. **Add the key to authorized_keys:**
```bash
echo "ssh-ed25519 AAAA..." >> ~/.ssh/authorized_keys
```

5. **Connect to localhost:2222:**
- In the app: host = `localhost`, port = `2222`, username = your login
- Click "Open Terminal"

6. **Check fingerprint:**
```bash
ssh-keyscan -p 2222 localhost
```
Compare the fingerprint with what the app shows on first connection.

7. **On fingerprint mismatch:**
- This means the server was reinstalled or the key was swapped (MITM)
- Do not trust the key without verification
- Delete the old key: `ssh-keygen -R localhost -p 2222`

## Зависимости

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_riverpod: ^2.6.1
  go_router: ^14.8.1
  dio: ^5.7.0
  flutter_secure_storage: ^9.2.2
  shared_preferences: ^2.3.3
  flex_color_scheme: ^8.1.1
  # SSH & crypto (dartssh2 ^2.2.0 в pubspec.lock резолвится в 2.11.0)
  dartssh2: ^2.2.0
  xterm: ^4.0.0
  pointycastle: ^3.9.1
  basic_utils: ^5.7.0
  pinenacl: ^0.6.0
  path_provider: ^2.1.5
```

## Documentation

- [TESTING.md](TESTING.md) — testing system, mock strategy, running
- [YANDEX_CLOUD.md](YANDEX_CLOUD.md) — SSH server in Yandex Cloud: pitfalls, diagnostics, bootstrap via password

## Status

- [x] Flutter SDK installed (3.29.2)
- [x] Linux Desktop toolchain configured
- [x] Project structure created
- [x] SettingsScreen implemented
- [x] ChatScreen implemented
- [x] Localization en/ru (gen_l10n + ARB)
- [x] Theme System/Light/Dark
- [x] go_router routes
- [x] Migration to Linux disk completed
- [x] Unit tests (45 tests, all passing)
- [x] Mock strategy (ISecureStorage + Dio interceptors)
- [x] Backend integration (POST /api/chat, retrieval, fallback)
- [x] Backend URL auto-detection (debug → localhost, release → prod)
- [x] RAG / Direct mode toggle
- [x] SSH module: Ed25519 generation (pinenacl)
- [x] SSH module: secure storage (flutter_secure_storage)
- [x] SSH module: host key verification + fingerprint saving
- [x] SSH module: SSH connection (dartssh2)
- [x] SSH module: interactive terminal (xterm)
- [x] SSH module: profile persistence (shared_preferences)
- [x] SSH module: error localization (SshErrorCode enum)
- [x] iOS: NSLocalNetworkUsageDescription
- [x] SSH module: key bootstrap via password (dartssh2, password + keyboard-interactive, no sshpass)
- [x] SSH module: in-memory password cache per session + working "Retry" button
- [x] Android build (APK built and tested on moto g 9 play, API 30)
- [ ] Displaying responses from LLM
