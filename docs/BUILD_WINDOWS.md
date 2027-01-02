# Building SolAgent for Windows

Step-by-step guide: how to build and run SolAgent on Windows 10/11 from scratch.
Designed for both humans and AI agents — commands can be executed as-is (PowerShell).

## TL;DR (for agent)

```powershell
git clone https://github.com/solplatform/solagent.git
cd solagent
flutter doctor -v              # нужно: [✓] Visual Studio - develop for Windows apps
flutter pub get                # перегенерирует windows/flutter/generated_plugin_registrant.*
flutter build windows --release
# результат: build\windows\x64\runner\Release\sol_agent.exe
```

Android SDK/Java/NDK for Windows build are **not needed** — `flutter doctor` may complain about
the "Android toolchain", this is normal and does not hinder the build.

## 1. What to Install

| Component | Why | How to install |
|---|---|---|
| **Flutter SDK 3.27.x** (Dart 3.6+) | build | [docs.flutter.dev/get-started/install/windows](https://docs.flutter.dev/get-started/install/windows) → extract to `C:\src\flutter`, add `C:\src\flutter\bin` to `PATH` |
| **Visual Studio 2022** (Community is enough) + workload **"Desktop development with C++"** | MSVC v143, Windows 10/11 SDK, CMake/Ninja | Visual Studio Installer → Modify → check "Desktop development with C++" → Install |
| **Git** | cloning | [git-scm.com](https://git-scm.com/download/win) |
| **Developer Mode** (Developer Mode) | Flutter creates symlinks for plugins (`windows/flutter/ephemeral/.plugin_symlinks`) | Settings → System → For developers → Developer Mode = On, or `start ms-settings:developers` |

Via `winget` (Visual Studio, if installing from scratch):

```powershell
winget install --id Microsoft.VisualStudio.2022.Community --override "--quiet --add Microsoft.VisualStudio.Workload.NativeDesktop --includeRecommended"
```

> If VS is already installed without C++ — it is easier to open Visual Studio Installer → Modify → add the workload,
> than to reinstall.

Verification:

```powershell
flutter --version     # Flutter 3.27.x / Dart 3.6.x
flutter doctor -v
```

Should be green:

- `[✓] Windows Version (Windows 10 ... 64-bit)`
- `[✓] Visual Studio - develop for Windows apps` (version 17.x, MSVC v143, Windows 10/11 SDK)
- `[✓] Flutter`

If `Visual Studio` is not found — C++ workload not added; if error about symlinks during build —
Developer Mode is not enabled (or run the terminal as administrator).

## 2. Cloning and Dependencies

```powershell
git clone https://github.com/solplatform/solagent.git
cd solagent
flutter pub get
```

`flutter pub get` regenerates `windows/flutter/generated_plugin_registrant.cc`,
`generated_plugin_registrant.h` and `generated_plugins.cmake` (these files are committed to the repository,
but always rebuilt for the current `pubspec.yaml`). Native Windows plugins in the project:
`file_selector_windows`, `flutter_secure_storage_windows`, `url_launcher_windows`;
`device_info_plus`, `package_info_plus`, `shared_preferences`, `path_provider` — pure-Dart/FFI,
do not require separate registration.

## 3. Running (debug)

```powershell
flutter run -d windows
# open settings screen immediately:
flutter run -d windows --dart-define=OPEN_SETTINGS=true
```

Logs (`debugPrint`) go to the terminal console.

## 4. Release Build

```powershell
flutter build windows --release
```

Result — directory `build\windows\x64\runner\Release\`:

```
sol_agent.exe
flutter_windows.dll
file_selector_windows_plugin.dll
flutter_secure_storage_windows_plugin.dll
url_launcher_windows_plugin.dll
data\ (app.so, icudtl.dat, flutter_assets\...)
```

Run: `build\windows\x64\runner\Release\sol_agent.exe`.

**Distribution:** the directory is packaged as a zip as a whole — `sol_agent.exe` without adjacent `data\` and DLLs does not work:

```powershell
Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath solagent-windows-x64.zip -Force
```

Requirements on the user's machine: Windows 10 1809+ / 11 (x64) and
**Visual C++ Redistributable 2015–2022 (x64)** (usually already installed on Win10/11; if the exe does
not start with an error about `VCRUNTIME140.dll` — install `vc_redist.x64.exe`).

## 5. Post-Build Checklist (smoke test)

1. Window opens with title **SolAgent**, default size 1280×720.
2. Settings: enter LLM key → save → **restart the app** → key is in place
   (secure storage: `%APPDATA%\SolPlatform\SolAgent\*.secure`, AES-GCM; encryption key — in
   Windows Credential Manager). In logs — absence of `flutter_secure_storage` errors.
3. Servers → "Add server": login by password → bootstrap installs key on server
   (`grep solagent@ ~/.ssh/authorized_keys`, comment `solagent@<deviceId>`), then login by key.
4. Device ID: in the bootstrap log, a comment like `solagent@windows:<computerName>`
   (`DeviceInfoPlugin().windowsInfo.computerName`).
5. Server terminal (xterm) — commands execute, output is displayed.
6. Chat: attach PDF (`file_selector_windows`) — file is read and goes into context.
7. Links in responses and Help → open in the default browser (`url_launcher_windows`).
8. Help → "Check for updates": version is read from the `sol_agent.exe` resource
   (`package_info_plus`) and compared with the latest GitHub Release tag.
9. If `%USERPROFILE%\.ssh` has `id_ed25519`/`id_rsa` — the log shows
   `[LocalSshKeys] loaded ...` (local keys are used if the server password is unavailable).

## 6. Common Issues

| Symptom | Cause | Solution |
|---|---|---|
| `Building with plugins requires symlink support. Please enable Developer Mode in your system settings.` | Developer Mode not enabled | Enable Developer Mode (`start ms-settings:developers`) or run the terminal as administrator |
| `Unable to find suitable Visual Studio toolchain. Please run flutter doctor` / `flutter doctor` shows `✗ Visual Studio` | "Desktop development with C++" workload or Windows SDK not installed | Visual Studio Installer → Modify → add workload and Windows 10/11 SDK |
| CMake: `Windows SDK ... not found` / `MSB8036` | No Windows SDK | In VS Installer, check "Windows 10 SDK" or "Windows 11 SDK" |
| Error about path too long (`path too long`) | path > 260 characters | Clone to a short path (`C:\src\solagent`) or enable `LongPathsEnabled` in the registry |
| exe on another machine: `VCRUNTIME140.dll not found` | No VC++ Redistributable | Install `vc_redist.x64.exe` (2015–2022, x64) |
| Strange incremental build errors | Outdated `build\windows` | `flutter clean`, then `flutter pub get` and again `flutter build windows --release` |
| `flutter doctor` complains about Android toolchain / Chrome | Not related to Windows build | Ignore |

## 7. Icon, Name, Version

- **Icon:** `picture/premium-app-icon-2.jpg` → `dart run flutter_launcher_icons`
  (config `flutter_launcher_icons.yaml`, `windows.generate: true`), result —
  `windows/runner/resources/app_icon.ico` (+ android/ios).
- **Window name/metadata:** `windows/runner/main.cpp` (title `SolAgent`, 1280×720) and
  `windows/runner/Runner.rc` (`CompanyName`, `ProductName`, `FileDescription`).
- **Version:** taken from `pubspec.yaml` (`version: X.Y.Z+N`) — CMake inserts it into the resource
  `sol_agent.exe` (`FLUTTER_VERSION`), so the version needs to be bumped before release build.
- **`CompanyName`/`ProductName` in `Runner.rc` should not be changed after release**: the path
  `%APPDATA%\SolPlatform\SolAgent\` is built from them — on change, users will "lose" their saved
  SSH keys, `HostKeyStore`, and API keys.

## 8. Code Checks (optional)

```powershell
flutter analyze
flutter test
```

`flutter test` includes the live test `test/features/settings/gigachat_token_test.dart`: it requires
the environment variable `SOLAGENT_GIGACHAT_KEY` (GigaChat base64 key) and without it **intentionally fails**
(`exit(1)`). If the key is not present — this is the only expected "red" test.

## 9. For AI Agent: Execution Protocol

1. `flutter doctor -v` → if there is no `[✓] Visual Studio - develop for Windows apps`, install
   Visual Studio 2022 with workload "Desktop development with C++" (see §1), then repeat.
2. If the build fails on plugin symlinks — enable Developer Mode and restart the terminal.
3. `flutter pub get` → `flutter build windows --release`.
4. Check that `build\windows\x64\runner\Release\sol_agent.exe` exists and `data\` is nearby.
5. (Optional) `Compress-Archive` the directory to `solagent-windows-x64.zip`.
6. Run `sol_agent.exe` and go through the checklist §5; on failure, check stderr/console.
7. Do not change `windows/runner/Runner.rc` (`CompanyName`/`ProductName`) and do not rename
   `BINARY_NAME` in `windows/CMakeLists.txt` without necessity.
