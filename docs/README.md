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
│   │       └── api_provider.dart     # Dio для API
│   ├── features/
│   │   ├── settings/
│   │   │   ├── settings_screen.dart   # Экран настроек
│   │   │   └── settings_provider.dart # State для настроек
│   │   └── chat/
│   │       └── chat_screen.dart       # Экран чата
├── assets/
│   └── translations/
│       ├── en.json                    # Английские переводы
│       └── ru.json                    # Русские переводы
├── linux/                             # Linux Desktop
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
- **Тема** — System / Light / Dark (SegmentedButton)
- **Язык** — English / Русский (SegmentedButton)
- **Save** — сохраняет все настройки
- **Test Connection** — проверяет соединение с сервером
- **Go to Chat** — переход в чат

### ChatScreen

- Список сообщений
- Поле ввода с кнопкой отправки
- Кнопка Settings в AppBar

**Отправка сообщений:**

Чат отправляет POST-запрос напрямую к LLM-провайдеру (настроенному в Settings), а не к бэкенду.

**Формат запроса — OpenAI-compatible (совместимо со всеми провайдерами):**

```
POST $baseUrl$chatEndpoint
Authorization: Bearer <apiKey>  (или просто <apiKey> для GigaChat)
```

Тело запроса:
```json
{
  "model": "<модель>",
  "messages": [{"role": "user", "content": "<текст пользователя>"}],
  "stream": false
}
```

Ответ:
```json
{
  "choices": [{
    "message": {
      "content": "<ответ LLM>"
    }
  }]
}
```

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

Используется стандартный механизм Flutter через `LocalizationsDelegate` и JSON-файлы.

### Структура

| Файл | Назначение |
|------|-----------|
| `lib/core/localization/app_localizations.dart` | `LocalizationsDelegate` + класс `AppLocalizations` с геттерами для каждого перевода |
| `assets/translations/en.json` | Английские переводы |
| `assets/translations/ru.json` | Русские переводы |

### Использование

1. **В `MaterialApp.router`** добавить делегат:
```dart
localizationsDelegates: const [
  AppLocalizationsDelegate(),
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
],
supportedLocales: const [
  Locale('en'),
  Locale('ru'),
],
locale: appLocale,
```

2. **Получить переводы в виджете**:
```dart
final l10n = AppLocalizations.of(context)!;
Text(l10n.settings)  // "Settings" или "Настройки"
```

3. **Добавить новый перевод**:
   - Добавить ключ в `en.json` и `ru.json`
   - Добавить геттер в `AppLocalizations`
   - Использовать `l10n.key` в коде

### Доступные ключи

| Категория | Ключи |
|-----------|-------|
| Экран настроек | `settings`, `api_configuration`, `app_preferences`, `configure_first`, `api_key`, `model`, `domain`, `domain_hint`, `save`, `test_connection`, `go_to_chat`, `chat_unavailable`, `saved`, `connection_ok`, `connection_failed`, `invalid_api_key`, `vpn_warning`, `copy`, `copied_to_clipboard` |
| Экран чата | `chat`, `send`, `enter_message`, `no_messages`, `start_conversation`, `thinking`, `clear_chat` |
| Общие | `error`, `unknown_error`, `loading`, `cancel`, `confirm`, `delete`, `retry` |
| Тема и язык | `theme`, `theme_system`, `theme_light`, `theme_dark`, `language`, `english`, `russian` |
| Провайдеры | `provider`, `provider_gigachat`, `provider_openai`, `provider_grok`, `provider_openrouter`, `provider_custom`, `base_url`, `base_url_hint` |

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

### Android

```bash
flutter run -d android
```

## Backend

Серверная часть (Python/FastAPI + RAG) развёрнута на `PLACEHOLDER_PROD_SERVER`:

| Поддомен | Порт | Проект | Описание |
|----------|------|--------|----------|
| `api.solplatform.pro` | 8001 | `~/Projects/SolAgent-prod` | Production |
| `dev.solplatform.pro` | 8000 | `~/Projects/SolAgent` | Development |
| `solplatform.pro` | — | — | Landing page |

Полная документация в проекте на сервере: `~/Projects/SolAgent/PROJECT.md`

Все эндпоинты работают через HTTPS с SSL-сертификатами Let's Encrypt.

## Зависимости

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_riverpod: ^2.6.1
  go_router: ^14.6.1
  dio: ^5.7.0
  flutter_secure_storage: ^9.2.2
  shared_preferences: ^2.3.3
  flex_color_scheme: ^8.1.1
```

## Документация

- [TESTING.md](TESTING.md) — система тестирования, mock-стратегия, запуск

## Статус

- [x] Flutter SDK установлен (3.29.2)
- [x] Linux Desktop toolchain настроен
- [x] Структура проекта создана
- [x] SettingsScreen реализован
- [x] ChatScreen реализован
- [x] Локализация en/ru
- [x] Тема System/Light/Dark
- [x] go_router маршруты
- [x] Перенос на Linux-диск завершён
- [x] Unit-тесты (45 тестов, все проходят)
- [x] Mock-стратегия (ISecureStorage + Dio interceptors)
- [ ] Интеграция с Backend (отправка сообщений)
- [ ] Отображение ответов от LLM
- [ ] Android-сборка
