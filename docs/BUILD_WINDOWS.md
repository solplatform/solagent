# Сборка SolAgent под Windows

Пошаговый гайд: как собрать и запустить SolAgent на Windows 10/11 с нуля.
Рассчитан и на человека, и на ИИ-агента — команды можно выполнять как есть (PowerShell).

## TL;DR (для агента)

```powershell
git clone https://github.com/solplatform/solagent.git
cd solagent
flutter doctor -v              # нужно: [✓] Visual Studio - develop for Windows apps
flutter pub get                # перегенерирует windows/flutter/generated_plugin_registrant.*
flutter build windows --release
# результат: build\windows\x64\runner\Release\sol_agent.exe
```

Android SDK/Java/NDK для Windows-сборки **не нужны** — `flutter doctor` может ругаться на
«Android toolchain», это нормально и сборке не мешает.

## 1. Что нужно установить

| Компонент | Зачем | Как поставить |
|---|---|---|
| **Flutter SDK 3.27.x** (Dart 3.6+) | сборка | [docs.flutter.dev/get-started/install/windows](https://docs.flutter.dev/get-started/install/windows) → распаковать в `C:\src\flutter`, добавить `C:\src\flutter\bin` в `PATH` |
| **Visual Studio 2022** (Community достаточно) + workload **«Desktop development with C++»** | MSVC v143, Windows 10/11 SDK, CMake/Ninja | Visual Studio Installer → Modify → отметить «Desktop development with C++» → Install |
| **Git** | клонирование | [git-scm.com](https://git-scm.com/download/win) |
| **Режим разработчика** (Developer Mode) | Flutter создаёт симлинки для плагинов (`windows/flutter/ephemeral/.plugin_symlinks`) | Settings → System → For developers → Developer Mode = On, либо `start ms-settings:developers` |

Через `winget` (Visual Studio, если ставить с нуля):

```powershell
winget install --id Microsoft.VisualStudio.2022.Community --override "--quiet --add Microsoft.VisualStudio.Workload.NativeDesktop --includeRecommended"
```

> Если VS уже стоит без C++ — проще открыть Visual Studio Installer → Modify → добавить workload,
> чем переустанавливать.

Проверка:

```powershell
flutter --version     # Flutter 3.27.x / Dart 3.6.x
flutter doctor -v
```

Должно быть зелёным:

- `[✓] Windows Version (Windows 10 ... 64-bit)`
- `[✓] Visual Studio - develop for Windows apps` (version 17.x, MSVC v143, Windows 10/11 SDK)
- `[✓] Flutter`

Если `Visual Studio` не найден — не добавлен workload C++; если ошибка про симлинки при сборке —
не включён режим разработчика (либо запустить терминал от администратора).

## 2. Клонирование и зависимости

```powershell
git clone https://github.com/solplatform/solagent.git
cd solagent
flutter pub get
```

`flutter pub get` перегенерирует `windows/flutter/generated_plugin_registrant.cc`,
`generated_plugin_registrant.h` и `generated_plugins.cmake` (эти файлы коммитятся в репозиторий,
но всегда пересобираются под текущий `pubspec.yaml`). Нативные Windows-плагины в проекте:
`file_selector_windows`, `flutter_secure_storage_windows`, `url_launcher_windows`;
`device_info_plus`, `package_info_plus`, `shared_preferences`, `path_provider` — pure-Dart/FFI,
отдельной регистрации не требуют.

## 3. Запуск (debug)

```powershell
flutter run -d windows
# сразу открыть экран настроек:
flutter run -d windows --dart-define=OPEN_SETTINGS=true
```

Логи (`debugPrint`) идут в консоль терминала.

## 4. Release-сборка

```powershell
flutter build windows --release
```

Результат — каталог `build\windows\x64\runner\Release\`:

```
sol_agent.exe
flutter_windows.dll
file_selector_windows_plugin.dll
flutter_secure_storage_windows_plugin.dll
url_launcher_windows_plugin.dll
data\ (app.so, icudtl.dat, flutter_assets\...)
```

Запуск: `build\windows\x64\runner\Release\sol_agent.exe`.

**Раздача:** каталог упаковывается в zip целиком — `sol_agent.exe` без соседних `data\` и DLL не работает:

```powershell
Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath solagent-windows-x64.zip -Force
```

Требования на машине пользователя: Windows 10 1809+ / 11 (x64) и
**Visual C++ Redistributable 2015–2022 (x64)** (на Win10/11 обычно уже установлен; если exe не
стартует с ошибкой про `VCRUNTIME140.dll` — поставить `vc_redist.x64.exe`).

## 5. Чек-лист после сборки (smoke test)

1. Окно открывается с заголовком **SolAgent**, размер по умолчанию 1280×720.
2. Settings: ввести LLM-ключ → сохранить → **перезапустить приложение** → ключ на месте
   (secure storage: `%APPDATA%\SolPlatform\SolAgent\*.secure`, AES-GCM; ключ шифрования — в
   Windows Credential Manager). В логах — отсутствие ошибок `flutter_secure_storage`.
3. Servers → «Добавить сервер»: вход по паролю → bootstrap ставит ключ на сервер
   (`grep solagent@ ~/.ssh/authorized_keys`, comment `solagent@<deviceId>`), затем вход по ключу.
4. ID устройства: в логе bootstrap comment вида `solagent@windows:<computerName>`
   (`DeviceInfoPlugin().windowsInfo.computerName`).
5. Терминал сервера (xterm) — команды выполняются, вывод отображается.
6. Чат: прикрепить PDF (`file_selector_windows`) — файл читается и уходит в контекст.
7. Ссылки в ответах и Help → открываются в браузере по умолчанию (`url_launcher_windows`).
8. Help → «Проверить обновления»: версия читается из ресурса `sol_agent.exe`
   (`package_info_plus`) и сравнивается с тегом последнего GitHub Release.
9. Если в `%USERPROFILE%\.ssh` есть `id_ed25519`/`id_rsa` — в логе появляется
   `[LocalSshKeys] loaded ...` (локальные ключи используются, если пароль на сервере недоступен).

## 6. Типичные проблемы

| Симптом | Причина | Решение |
|---|---|---|
| `Building with plugins requires symlink support. Please enable Developer Mode in your system settings.` | не включён режим разработчика | включить Developer Mode (`start ms-settings:developers`) или запустить терминал от администратора |
| `Unable to find suitable Visual Studio toolchain. Please run flutter doctor` / `flutter doctor` показывает `✗ Visual Studio` | не установлен workload «Desktop development with C++» или Windows SDK | Visual Studio Installer → Modify → добавить workload и Windows 10/11 SDK |
| CMake: `Windows SDK ... not found` / `MSB8036` | нет Windows SDK | в VS Installer отметить «Windows 10 SDK» или «Windows 11 SDK» |
| Ошибка про слишком длинный путь (`path too long`) | путь > 260 символов | клонировать в короткий путь (`C:\src\solagent`) или включить `LongPathsEnabled` в реестре |
| exe на другой машине: `VCRUNTIME140.dll not found` | нет VC++ Redistributable | установить `vc_redist.x64.exe` (2015–2022, x64) |
| Странные ошибки инкрементальной сборки | устаревший `build\windows` | `flutter clean`, затем `flutter pub get` и снова `flutter build windows --release` |
| `flutter doctor` ругается на Android toolchain / Chrome | не относится к Windows-сборке | игнорировать |

## 7. Иконка, название, версия

- **Иконка:** `picture/premium-app-icon-2.jpg` → `dart run flutter_launcher_icons`
  (конфиг `flutter_launcher_icons.yaml`, `windows.generate: true`), результат —
  `windows/runner/resources/app_icon.ico` (+ android/ios).
- **Название окна/метаданные:** `windows/runner/main.cpp` (заголовок `SolAgent`, 1280×720) и
  `windows/runner/Runner.rc` (`CompanyName`, `ProductName`, `FileDescription`).
- **Версия:** берётся из `pubspec.yaml` (`version: X.Y.Z+N`) — CMake подставляет её в ресурс
  `sol_agent.exe` (`FLUTTER_VERSION`), поэтому перед релизной сборкой версию нужно поднять.
- **`CompanyName`/`ProductName` в `Runner.rc` менять после релиза нельзя**: из них строится путь
  `%APPDATA%\SolPlatform\SolAgent\` — при смене у пользователей «потеряются» сохранённые
  SSH-ключи, `HostKeyStore` и API-ключи.

## 8. Проверки кода (опционально)

```powershell
flutter analyze
flutter test
```

`flutter test` включает live-тест `test/features/settings/gigachat_token_test.dart`: он требует
переменную окружения `SOLAGENT_GIGACHAT_KEY` (base64-ключ GigaChat) и без неё **падает намеренно**
(`exit(1)`). Если ключа нет — это единственный ожидаемый «красный» тест.

## 9. Для ИИ-агента: протокол выполнения

1. `flutter doctor -v` → если нет `[✓] Visual Studio - develop for Windows apps`, установить
   Visual Studio 2022 с workload «Desktop development with C++» (см. §1), затем повторить.
2. Если сборка падает на симлинках плагинов — включить режим разработчика и перезапустить терминал.
3. `flutter pub get` → `flutter build windows --release`.
4. Проверить, что существует `build\windows\x64\runner\Release\sol_agent.exe` и рядом `data\`.
5. (Опционально) `Compress-Archive` каталога в `solagent-windows-x64.zip`.
6. Запустить `sol_agent.exe` и пройти чек-лист §5; при падении смотреть stderr/консоль.
7. Не менять `windows/runner/Runner.rc` (`CompanyName`/`ProductName`) и не переименовывать
   `BINARY_NAME` в `windows/CMakeLists.txt` без необходимости.
