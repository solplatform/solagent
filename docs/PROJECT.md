# SolAgent — Архитектура проекта

## Обзор

SolAgent — RAG-агент с поддержкой мульти-LLM (OpenAI, GigaChat, DeepSeek, Grok) и локальных баз знаний по доменам.

**Стек:**
- **Клиент:** Flutter (Dart) — Linux, Android, iOS, Web
- **Сервер:** Python 3.12 + FastAPI — RAG, ChromaDB, LLM
- **SSH:** dartssh2 — терминал и управление серверами

---

## Архитектура окружений

| Окружение | Домен | Порт | Где запущено | Назначение |
|-----------|-------|------|-------------|------------|
| **Dev** | `dev.solplatform.pro` | → `192.168.1.34:8000` | Локальная машина | Разработка |
| **Prod** | `api.solplatform.pro` | → `127.0.0.1:8002` | Сервер (`sol-agent-server`) | Продакшен |

### Сетевая схема

```
┌─────────────────────────────────────────────────────────┐
│  Интернет                                                  │
└────────────┬───────────────────────────┬────────────────┘
             │                           │
    dev.solplatform.pro          api.solplatform.pro
    (SSL: Lets Encrypt)          (SSL: Lets Encrypt)
             │                           │
             ▼                           ▼
┌─────────────────────────┐  ┌──────────────────────────────┐
│  Nginx на сервере        │  │  Nginx на сервере             │
│  :443 → 192.168.1.34:8000│  │  :443 → 127.0.0.1:8002       │
└────────────┬────────────┘  └────────────┬─────────────────┘
             │                             │
             ▼                             ▼
┌─────────────────────────┐  ┌──────────────────────────────┐
│  Локальная машина        │  │  Сервер (PLACEHOLDER_PROD_SERVER)       │
│  uvicorn --reload        │  │  /home/server/Projects/       │
│  :8000                   │  │  sol-agent-server/            │
│                          │  │  uvicorn :8002                │
└─────────────────────────┘  └──────────────────────────────┘
```

---

## Структура проекта

```
sol-agent/                  # Flutter-клиент
├── lib/
│   ├── main.dart           # Точка входа
│   ├── app.dart            # MaterialApp, Router, Localization
│   ├── core/
│   │   ├── router/
│   │   │   └── app_router.dart   # GoRouter: /, /chat, /servers, /settings
│   │   ├── theme/
│   │   │   └── app_theme.dart    # FlexColorScheme, dark/light mode
│   │   ├── network/
│   │   │   ├── api_provider.dart # Dio с API-ключом и allowed hosts
│   │   │   └── secure_storage_provider.dart  # flutter_secure_storage
│   │   └── localization/
│   ├── features/
│   │   ├── chat/
│   │   │   ├── chat_screen.dart      # UI чата с Markdown
│   │   │   ├── chat_provider.dart    # Riverpod: messages, loading, retrieval
│   │   │   ├── chat_service.dart     # LLM API calls (OpenAI-compatible)
│   │   │   └── backend_service.dart  # RAG retrieval → /api/chat
│   │   ├── settings/
│   │   │   ├── settings_screen.dart  # Настройки: API-ключ, модель, тема, язык
│   │   │   └── settings_provider.dart # State: API keys, model, theme, locale
│   │   └── servers/                  # SSH-модуль
│   ├── screens/servers/
│   │   ├── servers_screen.dart       # Список серверов
│   │   └── server_terminal_screen.dart # SSH-терминал (xterm)
│   ├── ssh/
│   │   ├── key_generator.dart        # RSA/ED25519 генерация ключей
│   │   ├── key_storage.dart          # Сохранение ключей в secure storage
│   │   ├── host_key_store.dart       # Кэш хост-ключей SSH
│   │   ├── ssh_bootstrap_service.dart# Автоматическая установка ключа на сервер
│   │   ├── ssh_client_service.dart   # SSH-клиент (dartssh2)
│   │   ├── ssh_errors.dart           # Маппинг ошибок SSH
│   │   └── ssh_bootstrap_result.dart # Результат bootstrap
│   ├── data/
│   │   └── server_profile_store.dart # Хранение профилей серверов
│   ├── models/
│   │   └── server_profile.dart       # Модель профиля сервера
│   └── l10n/
│       ├── app_en.arb                # Английская локализация
│       ├── app_ru.arb                # Русская локализация
│       └── app_localizations.dart    # Сгенерированные классы
├── pubspec.yaml
└── l10n.yaml

sol-agent-server/           # Python-бэкенд (FastAPI)
├── app/
│   ├── main.py             # FastAPI app, CORS, middleware
│   ├── config.py           # pydantic-settings (.env)
│   ├── core/
│   │   ├── logging.py      # Console + RotatingFileHandler
│   │   └── security.py     # X-API-Key verification
│   ├── api/routes/
│   │   ├── health.py       # GET /api/health
│   │   ├── domains.py      # GET /api/domains
│   │   ├── chat.py         # POST /api/chat — RAG + LLM
│   │   └── upload.py       # POST /api/upload — admin-only
│   ├── domains/manager.py  # Список/проверка доменов
│   ├── models/schemas.py   # Pydantic схемы
│   ├── rag/engine.py       # RAG: split → embed → ChromaDB → search
│   └── llm/client.py       # OpenAI-compatible API wrapper
├── domains/{name}/
│   ├── documents/          # Загруженные файлы (.md, .pdf)
│   └── chroma_db/          # Векторная БД ChromaDB
├── scripts/
│   └── index_domain.py     # CLI для индексации доменов
├── .env                    # APP_NAME, DEBUG, HOST, PORT
├── requirements.txt
└── start-dev.sh
```

---

## API Сервера

### Health Check
```
GET /api/health
→ {"status": "ok"}
```

### RAG Chat
```
POST /api/chat
Body: {"domain": "flexisip", "question": "...", "k": 4}
→ {"domain": "flexisip", "chunks": [{"text", "source", "score"}]}
```

### Domains
```
GET /api/domains
→ [{"name": "flexisip", "description": "...", "documents": [...]}]
```

### Upload (admin-only)
```
POST /api/upload
Header: X-API-Key: <admin_key>
Body: multipart/form-data
→ {"uploaded": [...]}
```

---

## RAG Pipeline

```
Документы (.md, .pdf)
    │
    ▼
[Парсер] unstructured + pypdf
    │
    ▼
[Сплиттер] RecursiveCharacterTextSplitter
    chunk_size=800, overlap=150
    │
    ▼
[Эмбеддинги] all-MiniLM-L6-v2
    │
    ▼
[ChromaDB] persist → domains/{name}/chroma_db/
    │
    ▼
[Поиск] similarity_search_with_relevance_scores(k=4)
    │
    ▼
[LLM] system prompt + контекст + question, temperature=0.3
```

---

## Клиент: Backend URL

| Режим | URL | Где |
|-------|-----|-----|
| Debug | `https://dev.solplatform.pro` | Nginx → локальная машина:8000 |
| Release | `https://api.solplatform.pro` | Nginx → сервер:8002 |

Реализовано в `SettingsNotifier.effectiveBackendUrl`:
```dart
static String get effectiveBackendUrl {
  if (kDebugMode) {
    return 'https://dev.solplatform.pro';
  }
  return 'https://api.solplatform.pro';
}
```

---

## SSH-модуль

### Flow bootstrap ключа
```
1. Генерация ключа (RSA/ED25519) → secure storage
2. Подключение к серверу по паролю
3. Копирование публичного ключа в ~/.ssh/authorized_keys
4. Проверка логина по ключу
5. Удаление пароля из secure storage
```

### Экраны
- **ServersScreen** — список серверов, добавление/редактирование
- **ServerTerminalScreen** — SSH-терминал (xterm.js) с поддержкой цветной подсветки

---

## Локализация

- ARB-файлы: `lib/l10n/app_en.arb`, `lib/l10n/app_ru.arb`
- Генерация: `flutter gen-l10n` (через l10n.yaml)
- Использование: `AppLocalizations.of(context)!`

---

## Запуск

### Сервер (локально)
```bash
cd sol-agent-server
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

### Сервер (продакшен на сервере)
```bash
cd /home/server/Projects/sol-agent-server
.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8002
```

### Клиент
```bash
cd sol-agent
flutter run -d linux      # Debug
flutter run -d linux --release  # Release
```

### Nginx (обновить после изменений)
```bash
sudo nginx -t && sudo systemctl reload nginx
```
