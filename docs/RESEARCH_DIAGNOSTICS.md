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
3. **Рассуждение** — LLM в выбранном режиме с `run_command` и другими tools.

## Хранение и «всегда в промпте»

`ServerResearchStore` хранит в SharedPreferences по id профиля сервера:

- `factsSections` + `factsCollectedAt` — результат детерминированной разведки;
- `researchReport` — последний финальный ответ в режиме «Исследование среды»;
- `diagnosticsReport` — последний финальный ответ в режиме «Диагностика».

`ServerResearchStore.buildPromptContext(profileId)` собирает текстовый блок
`<environment_facts>…</environment_facts>` + `<last_research_report>` +
`<last_diagnostics_report>`. Этот блок:

- **всегда** передаётся агенту в `AgentChatScreen` (все режимы, включая обычный чат)
  через `environmentContext` → добавляется к system prompt;
- передаётся в LLM-fix установщика (`InstallerStepExecutor.researchContextLoader`)
  как часть `<diagnostics>`;
- обновляется: факты — при первом запуске или при отправке в режиме
  «Исследование среды»; отчёты — после финального ответа в research/diagnostics.

### Актуальность (свежесть данных)

Данные со временем устаревают, поэтому:

- `ServerResearchSnapshot.defaultFactsTtl = 5 минут`;
- в режимах **research** и **diagnostics** факты среды пересобираются по SSH
  **перед каждым запросом** (всегда свежие);
- в обычном чате (`consultant`) факты обновляются автоматически, если прошло
  больше TTL или фактов ещё нет;
- перед выполнением **каждого шага установщика** `InstallerController`
  пересобирает факты среды (`_refreshEnvironmentFacts`) и сохраняет их;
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

- В `AgentChatScreen` AppBar — меню выбора режима (Чат / Исследование среды / Диагностика).
- В меню сервера (`ServersScreen`) — пункты «Исследование среды» и «Диагностика сервера»,
  открывают `AgentChatScreen` с нужным `initialMode`.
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
- Документы домена: `domains/<name>/00-research.md`, `00-diagnostics.md`
  (≤600 символов — требование валидатора `scripts/check_domain_docs.py`).
- После изменения документов: `python scripts/check_domain_docs.py` и
  `python scripts/index_domain.py --domain <name>` (переиндексация).
