# SolAgent — Flutter Frontend

## Описание

SolAgent — кроссплатформенное приложение на Flutter для взаимодействия с RAG-агентом.
Пользователь подключает свой LLM-ключ (OpenAI, Grok, OpenRouter и любые другие
OpenAI-compatible API) и задаёт вопросы по документам доменов.

## Архитектура

```
sol_agent/
├── lib/
│   ├── main.dart                     # Точка входа
│   ├── app.dart                      # MaterialApp + Router
│   ├── core/
│   │   ├── theme/
│   │   │   ├── app_theme.dart        # Light/Dark темы (FlexColorScheme)
│   │   │   ├── theme_provider.dart   # StateNotifier для темы
│   │   │   └── locale_provider.dart  # StateNotifier для языка
│   │   ├── localization/
│   │   │   └── app_localizations.dart # LocalizationsDelegate + AppLocalizations
│   │   ├── router/
│   │   │   └── app_router.dart       # GoRouter: /settings, /chat
│   │   └── network/
│   │       ├── api_provider.dart     # Dio для LLM-провайдеров (SSL-хак для Сбера)
│   │       └── secure_storage_provider.dart  # ISecureStorage + FlutterSecureStorage
│   ├── features/
│   │   ├── settings/
│   │   │   ├── settings_screen.dart   # Экран настроек
│   │   │   └── settings_provider.dart # State для настроек (apiKey, model, domain, backendUrl, useRetrieval)
│   │   └── chat/
│   │       ├── chat_screen.dart       # Экран чата
│   │       ├── chat_provider.dart     # StateNotifier: ChatState, ChatNotifier
│   │       ├── chat_service.dart      # HTTP-вызовы к LLM-провайдерам
│   │       └── backend_service.dart   # HTTP-вызовы к SolAgent-бэкенду (retrieval)
├── assets/
│   └── translations/
│       ├── en.json                    # Английские переводы
│       └── ru.json                    # Русские переводы
├── linux/                             # Linux Desktop
├── windows/                           # Windows Desktop
├── android/                           # Android
└── ios/                               # iOS
```

## Стек

| Компонент | Технология |
|-----------|-----------|
| State management | Riverpod |
| Навигация | go_router |
| HTTP-клиент | Dio |
| Хранение ключей | flutter_secure_storage |
| Настройки | shared_preferences |
| Темы | flex_color_scheme |

## Экраны

### SettingsScreen

- **API Key** — secure storage, показать/скрыть
- **Model** — текстовое поле с чипсами (по умолчанию `GigaChat-2-Max`)
- **Domain** — текстовое поле (по умолчанию `flexisip`)
- **Backend URL** — read-only, показывается автоматически: `http://localhost:8000 (debug)` или `https://api.solplatform.pro (release)`
- **Использовать базу знаний (RAG)** — переключатель (по умолчанию включён)
- **Тема** — System / Light / Dark (SegmentedButton)
- **Язык** — English / Русский (SegmentedButton)
- **Save** — сохраняет все настройки
- **Test Connection** — проверяет соединение с бэкендом (effective URL)
- **Go to Chat** — переход в чат

### ChatScreen

- Список сообщений
- Поле ввода с кнопкой отправки
- Кнопка Settings в AppBar
- Прикрепление файлов (.txt, .md, .pdf) — текст вставляется в промпт LLM (fallback, не RAG)

**Отправка сообщений:**

Два режима (переключатель в Settings — «Использовать базу знаний (RAG)»):

#### Режим RAG (useRetrieval = true, по умолчанию)

1. Клиент вызывает `POST $backendUrl/api/chat` с телом `{"domain": domain, "question": question, "k": 4}`
2. Бэкенд возвращает `{"domain": str, "chunks": [{"text", "source", "score"}]}`
3. Клиент формирует промпт:
   ```
   Контекст из базы знаний:
   <chunk1 text>

   ---

   <chunk2 text>
   ...

   Вопрос: <вопрос пользователя>
   ```
4. Промпт отправляется в LLM-провайдер (напрямую, через `chat_service.dart`)

#### Прямой режим (useRetrieval = false)

Клиент отправляет вопрос напрямую в LLM-провайдер (как было раньше).

#### Fallback

Если бэкенд недоступен (timeout, connection error) — автоматически fallback на прямой режим LLM с уведомлением в UI.

**Прикрепление файлов:**

Файлы (.txt, .md, .pdf) читаются клиентом и вставляются в промпт LLM как текст. Это **не RAG** — файл не отправляется на бэкенд.

> Для RAG-индексации документов загружайте их на сервер через `scripts/index_domain.py`.

---

### LLM-провайдеры

| Провайдер | baseUrl | chatEndpoint | Auth | Модели |
|-----------|---------|--------------|------|--------|
| **GigaChat** | `https://api.giga.chat/v1` | `/chat/completions` | `Authorization: <key>` (без Bearer) | GigaChat-2-Lite, GigaChat-2-Max, GigaChat-2-Pro, GigaChat-3-Ultra |
| **OpenAI** | `https://api.openai.com/v1` | `/chat/completions` | `Authorization: Bearer <key>` | gpt-4o-mini, gpt-4o, gpt-4-turbo, gpt-4, gpt-3.5-turbo, o1, o1-mini, o1-preview, o3-mini, claude-sonnet-4-0 |
| **DeepSeek** | `https://api.deepseek.com/v1` | `/chat/completions` | `Authorization: Bearer <key>` | deepseek-flash, deepseek-v4-pro |
| **Grok (xAI)** | `https://api.x.ai/v1` | `/chat/completions` | `Authorization: Bearer <key>` | grok-4.7, grok-4.20, grok-4.3, grok-build-0.1 |
| **OpenRouter** | `https://openrouter.ai/api/v1` | `/chat/completions` | `Authorization: Bearer <key>` | anthropic/claude-sonnet-4-0, anthropic/claude-3.5-sonnet, openai/gpt-6.2-astra, google/gemini-pro-1.5, deepseek/deepseek-flash |

**Авторизация GigaChat:**
- Токен получения: `POST https://ngw.devices.sberbank.ru:9443/api/v2/oauth`
- Тело: `scope=GIGACHAT_API_PERS` (физлица) или `GIGACHAT_API_B2B` (юрлица)
- Заголовок: `Authorization: <ключ_из_кабинета>` (без Bearer)
- Ответ: `{ "access_token": "<токен>", "expires_at": <timestamp> }`
- Токен действителен 30 минут

**SSL-сертификаты:**
Для доменов Сбера/GigaChat (`api.giga.chat`, `ngw.devices.sberbank.ru`) проверка SSL отключена через `badCertificateCallback`. Для остальных провайдеров (OpenAI, Grok и т.д.) — строгая проверка сертификатов.

**Models endpoint:**
```
GET https://api.giga.chat/v1/models
Authorization: <ключ_из_кабинета>
```
Ответ: `{ "data": [{ "id": "GigaChat-2-Max", ... }, ...] }`
POST $baseUrl/api/chat
```

где `baseUrl` берётся из настроек выбранного провайдера:

| Провайдер | baseUrl |
|-----------|---------|
| GigaChat | `https://gigachat.devices.sberbank.ru/api/v1` |
| OpenAI | `https://api.openai.com/v1` |
| DeepSeek | `https://api.deepseek.com/v1` |
| Grok | `https://api.x.ai/v1` |
| OpenRouter | `https://openrouter.ai/v1` |

Тело запроса:
```json
{
  "message": "<текст пользователя>",
  "domain": "<домен из настроек>",
  "api_key": "<API Key из secure storage>",
  "model": "<модель из настроек>"
}
```

Ответ ожидается:
```json
{
  "answer": "<ответ LLM>",
  "domain": "<домен>"
}
```

## Локализация

### Подход

Используется официальный Flutter `gen_l10n` с ARB-файлами. Генерация через `flutter gen-l10n` создаёт типобезопасный класс `AppLocalizations` с геттерами для каждого ключа.

### Структура

| Файл | Назначение |
|------|-----------|
| `l10n.yaml` | Конфигурация gen_l10n (arb-dir, template-arb-file, output) |
| `lib/l10n/app_en.arb` | Английские переводы (template) |
| `lib/l10n/app_ru.arb` | Русские переводы |
| `.dart_tool/flutter_gen/gen_l10n/app_localizations*.dart` | Сгенерированные файлы (не коммитятся) |

### Использование

1. **В `MaterialApp.router`** добавить делегат:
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

2. **Получить переводы в виджете**:
```dart
final l10n = AppLocalizations.of(context);
Text(l10n.settings)  // "Settings" или "Настройки"
```

3. **Добавить новый перевод**:
   - Добавить ключ в `app_en.arb` и `app_ru.arb`
   - Запустить `flutter gen-l10n`
   - Использовать `l10n.newKey` в коде

### SSH-модуль: ошибки через enum-код

SSH-модуль не использует английские строки в исключениях для UI. Вместо этого:

- `SshErrorCode` — enum с кодами ошибок (`hostKeyNotTrusted`, `connectionFailed`, `authFailed`, `keyNotFound`, `external`)
- Исключения (`SshConnectionException`, `SshKeyStorageException`, `HostKeyStoreException`) содержат `code` и опциональный `rawMessage`
- UI-слой мапит `code` на `AppLocalizations`-ключ
- Для `SshErrorCode.external` — `rawMessage` показывается как есть (без перевода)

### Переключение языка

Язык хранится в `SharedPreferences` и управляется через `localeProvider`:
```dart
ref.read(localeProvider.notifier).setLocale(const Locale('ru'));
```

При смене языка приложение не перезапускается — переводы загружаются динамически через `Localizations.of()`.

## Установка Flutter

Flutter SDK установлен в `/opt/flutter`.

### Настройка PATH

Добавь в `~/.bashrc`:
```bash
echo 'export PATH="/opt/flutter/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

Проверь:
```bash
flutter --version
```

### Linux Desktop toolchain

Установлены: clang, cmake, ninja-build, pkg-config, libgtk-3-dev, liblzma-dev

### Windows Desktop toolchain

> Полный пошаговый гайд (для человека и для ИИ-агента, с чек-листом и разбором типичных ошибок):
> [`docs/BUILD_WINDOWS.md`](BUILD_WINDOWS.md).

На Windows-машине нужны:

- **Visual Studio 2022** с workload **«Desktop development with C++»** (MSVC v143 + Windows 10/11 SDK);
- **Режим разработчика** (Settings → System → For developers) — Flutter создаёт симлинки для плагинов
  (`windows/flutter/ephemeral/.plugin_symlinks`); без него `flutter run/build windows` требует запуска от администратора;
- `flutter doctor -v` должен показывать `Visual Studio - develop for Windows apps`.

Сам каталог `windows/` генерируется и на Linux (`flutter create --platforms=windows .`), но **сборка
возможна только на Windows** — CMake/MSVC-цепочка на Linux/macOS недоступна.

## Запуск

### Linux Desktop

```bash
cd PLACEHOLDER_DEV_PATH/Projects/sol_agent
flutter run -d linux
```

**Флаги запуска:**
- `--dart-define=OPEN_SETTINGS=true` — сразу открыть экран настроек (для тестирования)

```bash
flutter run -d linux --dart-define=OPEN_SETTINGS=true
```

### Windows Desktop

```bash
flutter pub get
flutter run -d windows
```

Флаги те же, что и на Linux:

```bash
flutter run -d windows --dart-define=OPEN_SETTINGS=true
```

Платформенные особенности Windows:

- **SSH** — тот же `dartssh2`, внешние бинарники не нужны; локальные ключи берутся из
  `%USERPROFILE%\.ssh\id_*` (`LocalSshKeysLoader`: на Windows приоритет у `USERPROFILE`, а не `HOME` —
  в Git Bash `HOME` может быть в MSYS-виде `/c/Users/<user>`).
- **ID устройства** — `DeviceInfoPlugin().windowsInfo.computerName` (ветка уже есть в `DeviceIdManager`).
- **Секреты** (`flutter_secure_storage_windows 3.1.2`) — значения шифруются AES-GCM и лежат файлами
  `*.secure` в `%APPDATA%\SolPlatform\SolAgent\`, AES-ключ хранится в Windows Credential Manager
  (привязка к учётной записи Windows). Каталог строится из `CompanyName`/`ProductName` ресурса
  `sol_agent.exe` (`windows/runner/Runner.rc`) — **менять их после релиза нельзя**, иначе пользователи
  потеряют сохранённые ключи (SSH-ключи, `HostKeyStore`).
- **Версия приложения** (`package_info_plus`) читается из ресурса `sol_agent.exe` — `FLUTTER_VERSION`
  в `Runner.rc` подставляется CMake из `pubspec.yaml`, поэтому проверка обновлений сравнивает корректный SemVer.
- **Файлы/ссылки** — `file_selector_windows` (выбор PDF) и `url_launcher_windows`.

### Важные детали реализации

**Чтение `dart-define` в `main.dart`:**
`String.fromEnvironment` требует `const` — иначе флаг не читается:
```dart
const rawDefine = String.fromEnvironment('OPEN_SETTINGS');
const openSettings = rawDefine == 'true';
```

**Навигация при запуске:**
Роутер создаётся в `initState` `App` с `initialLocation` на основе флага:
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

**ref.listen в Riverpod 2.x:**
`ref.listen` можно использовать только в `build` методе `ConsumerWidget`, не в `initState`. Переносить из `initState` в `build`:
```dart
@override
Widget build(BuildContext context) {
  ref.listen<Settings>(settingsProvider, (prev, next) {
    // обработка изменений
  });
  // ...
}
```

**Форма настроек — черновик до нажатия Save:**
Поля API Key, модель, домен — это локальные `TextEditingController` в `SettingsScreen`. Они инициализируются в `initState` из `ref.read(settingsProvider)` и **никогда не синхронизируются обратно в state**.

| Действие | Когда сохраняется |
|----------|-------------------|
| Ввод текста в поля | Никогда |
| Смена провайдера | Никогда (только state) |
| Нажатие **Сохранить** | Всё пишется в SharedPreferences + SecureStorage |

Кнопка Save активна только когда форма «грязная» (`_isDirty = true`).

**Secure Storage:**
API Key хранится в `flutter_secure_storage` (криптографически защищённое хранилище ОС).
- `SecureStorage` — продакшен-реализация через `FlutterSecureStorage`
- `TestSecureStorage` — тестовая реализация через `Map` (переопределяется в тестах через `secureStorageProvider.overrideWith`)
- В продакшене `secureStorageProvider` возвращает `SecureStorage`, в тестах — `TestSecureStorage`
- Все методы обёрнуты в `try/catch` для устойчивости к сбоям ОС

Горячие клавиши:
- `r` — горячая перезагрузка
- `R` — полный перезапуск
- `q` — выход

### Сборка релиза

```bash
flutter build linux --release
```

Бинарник: `build/linux/x64/release/bundle/sol_agent`

#### Windows

```bash
flutter build windows --release
```

Каталог для распространения: `build\windows\x64\runner\Release\` (`sol_agent.exe` + `data\` + DLL плагинов;
`file_selector_windows_plugin.dll`, `flutter_secure_storage_windows_plugin.dll`, `url_launcher_windows_plugin.dll`).
Для передачи пользователю каталог упаковывается в zip целиком — `sol_agent.exe` без соседних файлов не запустится.

### Android

```bash
flutter run -d android
```

## Backend

Серверная часть (Python/FastAPI + RAG) развёрнута на `PLACEHOLDER_PROD_SERVER`. Исходный код бэкенда находится в отдельном репозитории `PLACEHOLDER_DEV_PATH/Projects/sol-agent-server/`.

### API для клиента

**POST `/api/chat`** — retrieval-запрос

Тело:
```json
{
  "domain": "flexisip",
  "question": "Какие документы по домену flexisip?",
  "k": 4
}
```

Ответ:
```json
{
  "domain": "flexisip",
  "chunks": [
    {
      "text": "текст фрагмента документа",
      "source": "filename.pdf",
      "score": 0.95
    }
  ]
}
```

**GET `/api/health`** — health-check

Ответ: `200 OK`

### Интеграция клиента с бэкендом

Клиент вызывает бэкенд через `BackendService` (`lib/features/chat/backend_service.dart`):
- `POST $backendUrl/api/chat` → retrieval chunks
- `GET $backendUrl/api/health` → проверка соединения (кнопка «Test Connection» в настройках)

**URL определяется автоматически по режиму сборки (без кастомного ввода):**

| Режим | URL | Когда использовать |
|-------|-----|-------------------|
| `kDebugMode` (debug) | `http://localhost:8000` | `flutter run` — локальная разработка |
| `kReleaseMode` (release) | `https://api.solplatform.pro` | `flutter build linux --release` — продакшн |

> **Для прода — собирайте release, URL будет prod. Для разработки — debug, URL будет localhost.**

### Индексация документов

Документы загружаются на сервер через скрипты бэкенда:
```bash
# Пример (см. sol_agent_backend/scripts/)
python scripts/index_domain.py --domain flexisip --path /path/to/docs
```

> **Важно:** файлы, прикреплённые через фронт-енд, НЕ отправляются на бэкенд — они вставляются в промпт LLM напрямую. Для RAG-индексации используйте `scripts/index_domain.py`.

### Агент в чате с сервером (KB-first)

- `AgentChatScreen` → `AgentProvider` (режим `consultant`, лимит итераций 12).
- На 1-й итерации `retrieve_knowledge` вызывается **принудительно** (не съедая итерацию), если
  `isKnowledgeQuestion(question)` (`lib/tools/agent_provider.dart`) — how-to/установка/настройка
  **или симптом/ошибка** («не могу», «не работает», «пароль», «логин», «401/403/404»,
  «diagnos»/«troubleshoot»). Без этого модель перебирала команды наугад и упиралась
  в «Превышен лимит итераций агента», так и не обратившись к RAG.
- Вопросы про вход/пароль `admin` бэкенд отдаёт детерминированно: `00-diagnostics.md`
  (проверка строки `accounts`/хеша, фикс, curl-проверка `/v1/admin/login`)
  + `quickstart/06-3b-admin-user.md` (SQL-upsert пароля).
- В промпте (`AgentPrompts.systemPrompt`) правило: при проблеме/ошибке СНАЧАЛА
  `retrieve_knowledge` с формулировкой симптома, затем проверка фактов на сервере и
  применение рецепта из базы знаний; плейсхолдеры (`<domain>`, `<admin-password>`)
  спрашивать через `request_user_input`, не запускать как есть.
- Подробнее: [RESEARCH_DIAGNOSTICS.md](RESEARCH_DIAGNOSTICS.md).

## SSH-модуль

### Генерация ключей

Клиент генерирует пары Ed25519 локально через `pinenacl` (`lib/ssh/key_generator.dart`). Приватный ключ форматируется через `OpenSSHEd25519KeyPair.toPem()` из dartssh2 — гарантирует 100% совместимость с парсером.

- **Приватный ключ** — хранится в `flutter_secure_storage` (криптографическое хранилище ОС). Никогда не логируется, не покидает устройство.
- **Публичный ключ** — пользователь копирует его и добавляет вручную в `~/.ssh/authorized_keys` на целевом сервере.
- **pinenacl** — осознанный выбор для Ed25519: нативная реализация Curve25519/Ed25519, не требует внешних зависимостей, работает на всех платформах.

### Хранение

`SshKeyStorage` (`lib/ssh/key_storage.dart`) обёртывает `flutter_secure_storage`:
- `savePrivateKey(id, pem)` — шифрует и сохраняет приватный ключ
- `readPrivateKey(id)` — читает расшифрованный ключ
- `deletePrivateKey(id)` — удаляет ключ
- `listKeyIds()` — список идентификаторов

### Хранение профилей серверов

`ServerProfileStore` (`lib/data/server_profile_store.dart`) хранит профили серверов в `shared_preferences`:
- Один ключ `server_profiles` = JSON-массив
- `loadAll()` → `List<ServerProfile>`
- `save(ServerProfile)` — добавляет или обновляет по id
- `delete(String id)` — удаляет по id
- `clear()` — удаляет все профили

**Важно:** приватные ключи НЕ хранятся в профилях — только `keyId` (ссылка на secure storage).

### Подключение и терминал

`SshClientService` (`lib/ssh/ssh_client_service.dart`) использует `dartssh2`:
- `connect(profile, privateKeyPem, onUnknownHostKey)` — подключение с верификацией хостового ключа
- `disconnect()` — отключение
- `runCommand(cmd)` → `SshCommandResult` — выполнение команды (заготовка для Фазы 4)
- `shell(cols, rows)` → `SSHSession` — интерактивная shell-сессия для терминала

**Host key verification:**
1. При первом подключении запрашивает fingerprint у пользователя через `onUnknownHostKey` колбэк
2. При доверии сохраняет fingerprint в `HostKeyStore` (secure storage, ключ `hostkey:host:port`)
3. При повторном подключении сравнивает с сохранённым
4. При несовпадении — выбрасывает `SshConnectionException(code: hostKeyMismatch)`
5. Приватный ключ читается из secure storage в память только на время сессии и затирается best-effort при `dispose()`

### Экран терминала

`ServerTerminalScreen` (`lib/screens/servers/server_terminal_screen.dart`) — StatefulWidget:
- Принимает `ServerProfile`, `SshKeyStorage`, `HostKeyStore` через конструктор
- В `initState` читает приватный ключ → подключается через `SshClientService`
- При неизвестном хосте показывает `AlertDialog` с fingerprint (локализованный)
- При успехе открывает `shell()` → рендерит `xterm` `Terminal` + `TerminalView`
- `session.stdout` → `Terminal.write()`
- `Terminal.onOutput` → `session.stdin.add()`
- AppBar показывает статус (terminalConnecting/Connected/Disconnected/Error) + кнопки disconnect/retry
- В `dispose` закрывает session и client, затирает строку ключа

### Локализация ошибок

SSH-модуль не использует английские строки в исключениях для UI:
- `SshErrorCode` — enum (`hostKeyNotTrusted`, `hostKeyMismatch`, `connectionFailed`, `authFailed`, `keyNotFound`, `external`)
- Исключения (`SshConnectionException`, `SshKeyStorageException`, `HostKeyStoreException`, `ServerProfileStoreException`) содержат `code` + опциональный `rawMessage`
- UI-слой мапит `code` на `AppLocalizations`-ключ
- `SshErrorCode.external` — `rawMessage` показывается как есть (без перевода)

### Bootstrap SSH-ключа по паролю

Сервис `SshBootstrapService` (`lib/ssh/ssh_bootstrap_service.dart`) автоматизирует установку SSH-ключа на сервер, когда известен только пароль.

**Алгоритм:**

1. Приложение подключается к серверу по паролю через `SSHClient` dartssh2:
   `onPasswordRequest: () => password` и `onUserInfoRequest: (r) => List.filled(r.prompts.length, password)`
   (второй нужен для серверов, предлагающих только `keyboard-interactive`/PAM вместо `password`)
   — **pure Dart, без внешних бинарников**, поэтому работает одинаково на Android/iOS/Linux/macOS.
2. По этому соединению выполняется удалённая POSIX sh-команда
   (`buildAuthorizedKeysCommand`), идемпотентно ставящая публичный ключ в `~/.ssh/authorized_keys`:
   - `umask 077`, создаёт `~/.ssh` (700) и `authorized_keys` (600)
   - Удаляет старые ключи с тем же comment (`solagent@<deviceId>`) — при переустановке ключа
     старый публичный ключ этого устройства не накапливается
   - Если ключа ещё нет (`grep -qxF`) — дописывает строку с корректным переводом строки,
     даже если файл не заканчивался `\n`
   - Остальные ключи (других устройств/пользователей) не трогаются
   - Замена `authorized_keys` атомарная: temp-файл в `~/.ssh` + `mv`
3. Парольный клиент закрывается; приложение подключается новым `SSHClient` (dartssh2)
   с сгенерированным Ed25519-ключом и проверяет вход по ключу
4. Если вход по ключу успешен — bootstrap завершён
5. Если вход по ключу не удался — ошибка `bootstrapVerifyFailed`, профиль **не сохраняется**

> **Почему не `ssh-copy-id`:** `ssh-copy-id` не читает stdin и всегда устанавливает
> локальный `~/.ssh/id*.pub` (или ключи из `ssh-agent`), игнорируя переданный ключ.
> Поэтому ключ ставится только удалённой командой через `SSHClient.execute()`.

**Безопасность:**

- Пароль **не пишется на диск** и не сохраняется в хранилище; он живёт только в памяти
  процесса на время сеанса: `SshSessionPasswordCache` (`lib/ssh/ssh_session_password_cache.dart`)
  помнит пароль для повторных попыток (ошибка сети / сервер был выключен), а
  `SshSessionAddServerDraft` — черновик последнего диалога «Добавить сервер» (включая пароль),
  чтобы после ошибки не вводить всё заново. Перезапуск приложения всё очищает.
- В `onPasswordRequest` dartssh2 пароль передаётся только на время подключения и не логируется
- Публичный ключ и остальные аргументы удалённой команды экранируются (`quoteShellArg`)
- Host key проверяется/сохраняется через `HostKeyStore` (при изменении — обновляется,
  как в `SshClientService.connect`)
- Приватный ключ сохраняется в `flutter_secure_storage` как обычно

**Результат и обработка ошибок:**

`SshBootstrapService.installKey()` возвращает `SshBootstrapResult`, а не бросает исключения:

| `SshErrorCode` | Когда | UI-сообщение |
|----------------|-------|--------------|
| `bootstrapAuthFailed` | Неверный пароль, пароль заблокирован (`passwd -S` → `L`) или сервер не принимает пароль (`SSHAuthFailError`) | "Ошибка аутентификации. Проверьте пароль и попробуйте снова." |
| `bootstrapVerifyFailed` | Вход по ключу не удался (`SSHAuthFailError`/`SSHError` на шаге проверки) | "Проверка входа по ключу не удалась. Ключ мог быть установлен некорректно." |
| `bootstrapFailed` | Сеть/DNS/таймаут/ошибка записи `authorized_keys` (`exitCode != 0`) | "Не удалось установить ключ" + rawMessage |

Важно: dartssh2 бросает объекты `SSHError` (например `SSHAuthFailError`), которые не являются
`Exception` — поэтому в сервисе используется явный `on SSHAuthFailError` / `on SSHError` и общий `catch`.

При ошибке приватный ключ удаляется из secure storage чтобы не мусорить. Профиль **не сохраняется** — пользователь может попробовать снова с другим паролем.

**Требования к окружению:**

- Внешние бинарники (`sshpass`, `ssh`) **не требуются** — всё на dartssh2 (pure Dart).
- Работает на Android, iOS, Linux/macOS desktop.

**Грабли и уроки (на будущее):**

1. **`ssh-copy-id` НЕ читает stdin.** Скрипт сам выбирает ключ:
   `DEFAULT_PUB_ID_FILE=$(ls -t "$HOME"/.ssh/id*.pub | head -n 1)` (или `ssh-add -L`, если есть
   `SSH_AUTH_SOCK`), а с `-f` просто делает `cat "$PUB_ID_FILE"`. Поэтому
   `echo '<pubkey>' | sshpass -p ... ssh-copy-id -f user@host` завершается с `exitCode=0` и
   `Number of key(s) added: 1`, но устанавливает **чужой локальный ключ** (`~/.ssh/id_*.pub`).
   Симптом в логе: `stderr: INFO: Source of key(s) to be installed: "/home/<user>/.ssh/id_*.pub"`.
   Вывод: никогда не использовать `ssh-copy-id` для передачи ключа через pipe — только `ssh` +
   удалённая команда (см. `buildAuthorizedKeysCommand`).
2. **dartssh2 бросает `SSHError`-объекты, а не `Exception`.** `SSHAuthFailError`, `SSHHostkeyError`
   и др. реализуют `SSHError` (`abstract class SSHError {}`), но НЕ `Exception`. Поэтому
   `on Exception catch (e)` их не ловит — ошибка вылетает наружу и в `ServerKeyService` попадает
   в общий `catch (e)` → `SshErrorCode.external`. Нужны явные `on SSHAuthFailError` /
   `on SSHError` и общий `catch (e)`; иначе Step verify всегда даёт `external` вместо
   `bootstrapVerifyFailed`.
3. **`$HOME` в одинарных кавычках не раскрывается.** `ssh-keygen -f '$HOME/.ssh/known_hosts'`
   в bash ищет буквальный файл `$HOME/.ssh/known_hosts` и молча падает (особенно с
   `2>/dev/null || true`). Если чистить `known_hosts` — только `"$HOME/..."`; в bootstrap это
   не нужно, т.к. `ssh` идёт с `UserKnownHostsFile=/dev/null`, а проверка ключа — через `HostKeyStore`.
4. **Не использовать `sshpass`/`Process.run` для bootstrap.** Была попытка (коммит 6bce7da)
   гонять `sshpass -e ssh`: на desktop это работало, но на Android нет `sshpass`, `ssh` и `sh`,
   а `Process.run` недоступен на web — на телефоне установка ключа падала с «sshpass не установлен».
   Поэтому bootstrap снова на dartssh2 (`onPasswordRequest`) + удалённая sh-команда.
   Если когда-нибудь понадобится sshpass на desktop — только как fallback с проверкой
   `Platform.isLinux`/наличия бинарника, и с `-e` (`SSHPASS`), а не `-p` (пароль виден в `ps`).
5. **dartssh2 2.11: сервер может не поддерживать метод `password`.** Например OpenSSH 10.2
   (Ubuntu) с `PasswordAuthentication no` предлагает `publickey,keyboard-interactive`
   (PAM-запрос пароля). С одним `onPasswordRequest` dartssh2 пробует `password`, получает отказ
   и падает с `SSHAuthFailError(All authentication methods failed)`. Нужно передавать оба
   колбэка: `onPasswordRequest` И `onUserInfoRequest` (отвечает паролем на промпты
   keyboard-interactive). Проверить методы сервера без пароля:
   `ssh -v -o BatchMode=yes -o PreferredAuthentications=none user@host true 2>&1 | grep 'that can continue'`.
   Также dartssh2 игнорирует список разрешённых методов из `SSH_Message_Userauth_Failure`
   и при неудаче всегда отдаёт `SSHAuthFailError('All authentication methods failed')`,
   поэтому неверный пароль и запрет парольной аутентификации не отличить — оба дают
   `bootstrapAuthFailed`; `bootstrapServerNoPasswordAuth` на практике не выставляется.
   В `SshClientService.connectWithPassword` (нужен для NOPASSWD) оба колбэка тоже заданы.
6. **Кнопка «Повторить» в диалоге ошибки bootstrap реально повторяет попытку** —
   пароль берётся из in-memory кэша сеанса `SshSessionPasswordCache` (для add-flow —
   из результата диалога/кэша), для reinstall — повторный вызов `_runReinstall`.
7. **`SocketException` печатает локальный (эфемерный) порт, а не целевой.** В Dart VM
   (`sdk/lib/_internal/vm/bin/socket_patch.dart`, `reportError` → `localPort`) при таймауте
   подключения в сообщении появляется что-то вроде `port = 45462` при реальном целевом порте 22.
   Не пугаться: `classifyBootstrapError` показывает в сообщении явный `host:port` профиля и
   вырезает `, port = N` из текста `SocketException` (`_sanitizeSocketError`).
8. **Как диагностировать:** искать в `debug.log` строки `[Bootstrap] _installKeyViaPassword`,
   `password auth OK`, `remote install exitCode=... stdout=... stderr=...`,
   `key install FAILED: code=...` и `[ServersScreen] _showBootstrapError START errorCode=...`;
   ключ, реально попавший на сервер, проверять по комментарию `solagent@<deviceId>`
   в `~/.ssh/authorized_keys`.
9. **Yandex Cloud:** VM может быть остановлена (дешёвый тариф/авто-стоп) → порт 22 таймаутится
   и с ноутбука, и с телефона (а в `SocketException` светится локальный порт телефона);
   на свежей Ubuntu OpenSSH 10.2 предлагает `publickey,keyboard-interactive` вместо `password`;
   IP может смениться после stop/start, если не зарезервирован; нужна Security Group с ingress TCP 22.
   Подробный чеклист и команды проверки — в [YANDEX_CLOUD.md](YANDEX_CLOUD.md).
10. **Заблокированный пароль = `SSHAuthFailError`, и desktop это маскирует fallback'ом.**
    На свежих VM (Yandex Cloud / cloud-init `lock_passwd: true`) в `/etc/shadow` хэш с
    префиксом `!`, `passwd -S <user>` → `L`, и PAM отклоняет любой пароль
    (`pam_unix(sshd:auth): authentication failure` в `auth.log`, ни одного
    `Accepted keyboard-interactive/pam`). Разблокировка: `sudo passwd -u <user>`
    (пароль остаётся прежним) или `sudo passwd <user>`.
    На Linux/macOS desktop после `bootstrapAuthFailed` срабатывает шаг 1b — установка
    локальным ключом `~/.ssh/id_*`, поэтому «в приложении на Linux работает, а на
    телефоне нет» — это не про приложение, а про заблокированный пароль (на Android/iOS
    локальных `~/.ssh` нет). Симптом в логе: `[Bootstrap] Step 1b: install public key via
    local SSH keys`, `[Bootstrap] key install (local key) SUCCESS`.
    Сообщение `bootstrapAuthFailed` и справка (ⓘ) теперь прямо подсказывают
    `passwd -S` / `sudo passwd -u`.

**UI (ServersScreen):**

- При добавлении сервера есть поле "Пароль сервера" и чекбокс "Сгенерировать ключ и установить на сервер"
- Если чекбокс выключен — работает старый ручной путь (генерация ключа, копирование публичного ключа, пользователь вручную добавляет в authorized_keys)
- Если чекбокс включён — вызывается `SshBootstrapService.installKey()`, и только при успехе профиль сохраняется
- В popup menu профиля есть пункт "Переустановить ключ" — генерирует новый ключ, вызывает bootstrap, обновляет `keyId` в профиле

**Когда bootstrap невозможен:**

- Сервер, где отключены и `PasswordAuthentication`, и `keyboard-interactive`/PAM (частый случай — `AuthenticationMethods publickey`) — используйте ручной путь
- Сервер с аутентификацией по ключу без пароля root — используйте ручной путь
- Сервер за NAT/firewall без проброса порта — проверьте сеть

**Ручной путь (альтернатива):**

1. Нажать "Сгенерировать SSH-ключ" → скопировать публичный ключ
2. Добавить ключ в `~/.ssh/authorized_keys` на сервере вручную:
   ```bash
   echo "ssh-ed25519 AAAA... solagent@..." >> ~/.ssh/authorized_keys
   chmod 600 ~/.ssh/authorized_keys
   ```
3. Сохранить профиль в приложении — терминал подключится по ключу

---

### Как проверить UI (happy-path)

Запуск: `flutter run -d linux`

1. **Переход на экран «Серверы»:**
   - На главном экране чата нажать иконку `Icons.terminal` в AppBar (первая кнопка справа)
   - Откроется экран «Серверы» с пустым списком и FAB «+ Add server»

2. **Добавление сервера:**
   - Нажать FAB (ключ) → появится диалог с полями Label / Host / Port / Username
   - Заполнить: host=`localhost`, port=`2222`, username=`<ваш_логин>`, label=`Test`
   - Нажать «Done» → профиль сохранён в `shared_preferences`, появился в списке

3. **Открытие терминала:**
   - В строке сервера нажать иконку `Icons.terminal` → откроется `ServerTerminalScreen`
   - Статус: `Connecting...` → при недоступном хосте: `Terminal error` + кнопка Retry
   - При доступном sshd: `Connected` → xterm-терминал, ввод команд
   - Кнопка `←` (back) в AppBar возвращает к списку серверов

4. **Отключение:**
   - При статусе `Connected` — кнопка `exit_to_app` в AppBar → disconnect → статус `Disconnected`

5. **Удаление сервера:**
   - В строке сервера нажать `delete_outline` → диалог подтверждения → удаление из списка и хранилища

> **Для реального подключения** нужен sshd на целевом хосте с публичным ключом в `~/.ssh/authorized_keys`.
> Локальный тест: см. секцию «Локальный sshd для тестирования» ниже.

### iOS: NSLocalNetworkUsageDescription

На iOS требуется разрешение на использование локальной сети для SSH-подключений:
- `ios/Runner/Info.plist` — ключ `NSLocalNetworkUsageDescription`
- `ios/Runner/en.lproj/InfoPlist.strings` — английский перевод
- `ios/Runner/ru.lproj/InfoPlist.strings` — русский перевод

### Локальный sshd для тестирования

Для тестирования SSH-подключения на Linux:

1. **Установка openssh-server:**
```bash
sudo apt install openssh-server
```

2. **Запуск отдельного экземпляра на порту 2222** (без трогания системного sshd):
```bash
# Создаём временный конфиг
cat > /tmp/sshd_test.conf << 'EOF'
Port 2222
PermitRootLogin yes
PasswordAuthentication no
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
EOF

# Запускаем
sudo /usr/sbin/sshd -f /tmp/sshd_test.conf
```

3. **Генерация ключа через приложение:**
- Открываем SolAgent → Серверы → + → Сгенерировать SSH-ключ
- Копируем публичный ключ

4. **Добавление ключа в authorized_keys:**
```bash
echo "ssh-ed25519 AAAA..." >> ~/.ssh/authorized_keys
```

5. **Подключение к localhost:2222:**
- В приложении: host = `localhost`, port = `2222`, username = ваш логин
- Нажмите "Открыть терминал"

6. **Проверка fingerprint:**
```bash
ssh-keyscan -p 2222 localhost
```
Сравните fingerprint с тем, что показывает приложение при первом подключении.

7. **При несовпадении fingerprint:**
- Это означает, что сервер был переустановлен или ключ подменён (MITM)
- Не доверяйте ключ без проверки
- Удалите старый ключ: `ssh-keygen -R localhost -p 2222`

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

## Документация

- [TESTING.md](TESTING.md) — система тестирования, mock-стратегия, запуск
- [YANDEX_CLOUD.md](YANDEX_CLOUD.md) — SSH-сервер в Yandex Cloud: грабли, диагностика, bootstrap по паролю

## Статус

- [x] Flutter SDK установлен (3.29.2)
- [x] Linux Desktop toolchain настроен
- [x] Структура проекта создана
- [x] SettingsScreen реализован
- [x] ChatScreen реализован
- [x] Локализация en/ru (gen_l10n + ARB)
- [x] Тема System/Light/Dark
- [x] go_router маршруты
- [x] Перенос на Linux-диск завершён
- [x] Unit-тесты (45 тестов, все проходят)
- [x] Mock-стратегия (ISecureStorage + Dio interceptors)
- [x] Интеграция с Backend (POST /api/chat, retrieval, fallback)
- [x] Backend URL автоопределение (debug → localhost, release → prod)
- [x] Переключатель RAG / Direct mode
- [x] SSH-модуль: генерация Ed25519 (pinenacl)
- [x] SSH-модуль: secure storage (flutter_secure_storage)
- [x] SSH-модуль: host key verification + сохранение fingerprint
- [x] SSH-модуль: SSH-подключение (dartssh2)
- [x] SSH-модуль: интерактивный терминал (xterm)
- [x] SSH-модуль: персистентность профилей (shared_preferences)
- [x] SSH-модуль: локализация ошибок (SshErrorCode enum)
- [x] iOS: NSLocalNetworkUsageDescription
- [x] SSH-модуль: bootstrap ключа по паролю (dartssh2, password + keyboard-interactive, без sshpass)
- [x] SSH-модуль: in-memory кэш пароля на сеанс + рабочая кнопка «Повторить»
- [x] Android-сборка (APK собран и проверен на moto g 9 play, API 30)
- [ ] Отображение ответов от LLM
