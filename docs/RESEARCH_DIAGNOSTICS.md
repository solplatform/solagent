# Исследование среды и диагностика (режимы агента)

## Что добавлено

| Компонент | Файл | Назначение |
|-----------|------|-----------|
| `AgentMode` | `lib/tools/agent_mode.dart` | Режимы: `consultant` (чат), `research` (исследование среды), `diagnostics` (диагностика) |
| `run_command` | `lib/tools/tool.dart`, `lib/tools/tool_executor.dart` | Универсальный shell-инструмент (команды выполняются с закрытым stdin, неинтерактивные) |
| Промпты режимов | `lib/prompts/agent_prompts.dart` | `systemPrompt`, `researchPrompt`, `diagnosticsPrompt`, `installerFixPrompt` |
| `EnvironmentProbeService` | `lib/domain_ops/execution/environment_probe_service.dart` | Детерминированный read-only сбор фактов среды одним SSH-вызовом |
| `ServerResearchStore` | `lib/data/server_research_store.dart` | Постоянное хранилище фактов и отчётов per profile (`server_research_v1_<profileId>`) |

## Архитектура: «факты + ожидания + рассуждение»

1. **Факты о среде** — `EnvironmentProbeService` собирает по SSH базовую разведку:
   ОС/ядро, `whoami/id/sudo`, ресурсы, failed/running systemd units, порты,
   ключевые бинари, docker-контейнеры, конфиги. Результат — `EnvironmentFacts`.
2. **Ожидания** — RAG-домен (`00-research.md`, `00-diagnostics.md`, `00-plan.md`,
   `08-7-server-check.md`). Бэкенд (`sol-agent-server`) отдаёт документы
   детерминированно по запросам `research …` / `diagnostics …`.
3. **Рассуждение** — LLM в чате с `run_command` и другими tools; факты среды
   подмешиваются в промпт из хранилища (без блокировки чата).

## Хранение и «всегда в промпте»

`ServerResearchStore` хранит в SharedPreferences по id профиля сервера:

- `factsSections` + `factsCollectedAt` — результат детерминированной разведки;
- `researchReport` — последний финальный ответ в режиме «Исследование среды»;
- `diagnosticsReport` — последний финальный ответ в режиме «Диагностика».

`ServerResearchStore.buildPromptContext(profileId)` собирает текстовый блок
`<environment_facts>…</environment_facts>` + `<last_research_report>` +
`<last_diagnostics_report>`. Этот блок:

- **всегда** передаётся агенту в `AgentChatScreen` из кэша (SharedPreferences)
  через `environmentContext` → добавляется к system prompt; перед вызовом LLM
  никакие SSH/RAG-анализы не выполняются (чат не блокируется);
- передаётся в LLM-fix установщика (`InstallerStepExecutor.researchContextLoader`)
  как часть `<diagnostics>`;
- обновляется: факты — в фоне после подключения чата (если TTL истёк или фактов
  нет) и в установщике перед каждым шагом.

### Актуальность (свежесть данных)

Данные со временем устаревают, поэтому:

- `ServerResearchSnapshot.defaultFactsTtl = 5 минут`;
- при открытии чата факты обновляются в фоне (после подключения SSH), не блокируя
  отправку сообщений и вызов LLM;
- `InstallerController.attachRunner` запускает pre-flight сбор фактов, а перед
  выполнением **каждого шага установщика** факты пересобираются
  (`_refreshEnvironmentFacts`) и сохраняются; в UI установщика показывается
  карточка «Проверка окружения»;
- устаревшие блоки помечаются в промпте атрибутом `stale="true"`, а к system
  prompt добавляется инструкция перепроверить такие факты инструментами
  (`run_command`, `systemctl_status`, `get_logs`, `check_ports`, …).

### Бюджет контекста (не экономим на промптах)

- факты среды в промпте — до 20 000 символов, отчёты — до 12 000 символов
  (в установщике — 12 000 / 6 000);
- вывод инструмента в историю — до 40 000 символов (голова+хвост);
- история диалога — последние 30 сообщений по 6 000 символов;
- `FailureDiagnostics` — до 6 000 символов, `<diagnostics>` в LLM-fix — до 16 000,
  вывод упавшей команды в промпте fix — до 12 000;
- лимиты итераций: consultant — 12, research — 35, diagnostics — 35.

## Поведение агентного цикла (ослабленные ограничения)

- Loop breaker считает только инфраструктурные ошибки (`exitCode == null`);
  non-zero exit команды — факт, а не «сервис недоступен».
- Повторный одинаковый tool call разрешён (до 3 раз), состояние могло измениться.
- Ошибка RAG не завершает цикл — возвращается модели как результат инструмента.
- `maxIterations`: consultant — 10, research/diagnostics — 25.
- В историю функции передаются `result`, `stderr`, `exitCode`, `success`
  (длинный вывод обрезается: голова + хвост, 16k символов).
- Передаётся история предыдущих ходов (последние 12 текстовых сообщений).
- Принудительный RAG на 1-й итерации — только в `consultant` и не съедает итерацию.

## UI

- Standalone-режимов «Исследование среды» / «Диагностика» в меню нет: без цели
  они не нужны. Цель — **Установка**.
- Исследование среды встроено в установщик: pre-flight карточка «Проверка
  окружения» (факты ОС/права/порты/сервисы/docker), обновление перед каждым
  шагом и передача фактов в LLM-fix.
- В чате факты среды лежат в кэше и подмешиваются в промпт; фоновое обновление
  идёт после подключения, не задерживая LLM.
- Кнопка установки (▶) в `AgentChatScreen`: если активный домен не выбран,
  тап открывает выбор домена; `Future<Domain?>` кэшируется в состоянии
  (раньше `FutureBuilder` пересоздавал future на каждом build и кнопка «мигала»
  неактивной).
- Очистка истории чата очищает и сохранённое исследование профиля.

## RAG-бэкенд (`PLACEHOLDER_DEV_PATH/Projects/sol-agent-server`)

> **Важно:** домены самостоятельные. У домена может быть свой `backendUrl`
> (`Domain.backendUrl`) и свой RAG-сервер со своими документами, никак не
> связанный с нашим. Клиент берёт чек-лист из `domain.backendUrl ??
> SettingsNotifier.effectiveBackendUrl`; если документа нет или запрос
> не удался — чек-лист просто не добавляется, режимы продолжают работать
> на фактах среды и инструменте `run_command`.


- `app/rag/engine.py`: `RESEARCH_QUERY_RE` → `00-research.md`,
  `DIAGNOSTICS_QUERY_RE` → `00-diagnostics.md` (проверяются раньше `about/plan`).
- Отдельный детерминированный маршрут `ADMIN_LOGIN_QUERY_RE` (проверяется раньше
  `DIAGNOSTICS_QUERY_RE`): вопросы про вход/пароль `admin` («не могу зайти под admin,
  логин или пароль неверные», «reset admin password») возвращают `00-diagnostics.md`
  + `quickstart/06-3b-admin-user.md` (проверка строки `accounts` и SQL-upsert пароля).
- `isKnowledgeQuestion()` (`lib/tools/agent_provider.dart`) — в `consultant`-чате на 1-й
  итерации принудительно вызывает `retrieve_knowledge` не только для how-to/установки,
  но и для симптомов/ошибок («не могу», «не работает», «пароль», «логин», «401/403/404»,
  «diagnos»/«troubleshoot»): иначе модель перебирает команды наугад и упирается в лимит
  итераций, так и не обратившись к RAG.
- Документы домена: `domains/<name>/00-research.md`, `00-diagnostics.md`
  (≤600 символов — требование валидатора `scripts/check_domain_docs.py`).
- После изменения документов: `python scripts/check_domain_docs.py` и
  `python scripts/index_domain.py --domain <name>` (переиндексация).
