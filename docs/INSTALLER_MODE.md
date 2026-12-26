# Установщик (Installer Mode)

## Что это

Отдельный экран установки домена (не чат): **детерминированный поток**, в котором RAG даёт план и команды, приложение выполняет их по SSH, а LLM в самом потоке не участвует.

Вход: чат с сервером (`AgentChatScreen`) → кнопка **«Установить домен»** → маршрут `/servers/install` (`InstallerScreen`).

Установщик не смешан с чатом: у него свой экран, своё состояние и своя персистентность. Промпта-установщика (`installerPrompt`) и агентного цикла больше нет — старая prompt-based схема удалена.

## Компоненты

| Компонент | Файл | Роль |
|---|---|---|
| `InstallerScreen` | `lib/features/installer/presentation/installer_screen.dart` | UI: SSH-подключение (host-key диалоги), диалог параметров, шаги, уведомления, «Сбросить установку» |
| `InstallerController` | `lib/features/installer/controller/installer_controller.dart` | Состояние: план, статусы, уведомления, факты среды; запуск шага/обновления/удаления, персистентность |
| `InstallerPlanBuilder`, `InstallerPlanParser` (`PlanParser`) | `.../services/installer_plan_builder.dart`, `.../parsing/installer_plan_parser.dart` | RAG → `00-plan.md` → шаги (`N. Title \| <checkCommand в обратных кавычках>`) |
| `InstallerRagRepository` | `.../data/installer_rag_repository.dart` | RAG-запросы установщика (about, plan, shell commands, uninstall, completion, verify) |
| `InstallerStepCommandProvider`, `InstallerCommandsExtractor`, `MarkdownCommandExtractor` | `.../services/…`, `.../parsing/…`, `lib/domain_ops/parsing/…` | Достают fenced-блоки `bash`/`sh`/`shell`; сортируют файлы по имени (числовой префикс) |
| `InstallerStepExecutor` | `.../services/installer_step_executor.dart` | precheck → команды → финальная проверка; повтор при падении; удаление |
| `ExecutionContext`, `CommandPreparer` | `lib/domain_ops/execution/` | Единый privilege-контекст (`sudo` для системных утилит) |
| `CheckResult` / `CheckOutcome` | `lib/domain_ops/execution/check_result.dart` | Трёхзначный результат проверки: `achieved` / `notAchieved` / `checkError` |
| `InstallerParameterService`, `InstallerParameterCatalog`, `PlaceholderResolver` | `.../services/…`, `.../models/…`, `lib/domain_ops/parsing/placeholder_resolver.dart` | Плейсхолдеры `<domain>`, `<admin-password>`…: запрос у пользователя, валидация, подстановка |
| `InstallerStateStore` | `.../data/installer_state_store.dart` | Персистентность: `installer_session_v2_<profileId>` (план + статусы) |
| `EnvironmentProbeService`, `ServerResearchStore` | `lib/domain_ops/execution/…`, `lib/data/server_research_store.dart` | Детерминированные факты о среде до и перед каждым шагом |

## RAG-запросы установщика

| Что | Запрос (`question`) | Что возвращает сервер |
|---|---|---|
| About (при старте/возобновлении) | `about overview what is <Name> purpose links lang=<ru\|en>` (k=1) | `00-about.md` или `00-about.<lang>.md` — целиком |
| План | `installation plan list of steps` (k=1) | `00-plan.md` — целиком |
| Команды шага | `shell commands NN- quickstart <title>` (k=4; для шага 1 — k=10) | Все split-файлы шага `quickstart/NN-*.md` |
| Удаление шага | `uninstall remove commands for step N: <title>` (k=4) | `quickstart/uninstall/NN-*.md` |
| Завершение | `invitation client app Android install link how to connect domain admin login` (k=1) | `quickstart/08-6-client-app.md` |
| Проверка сервера | `verify raised server health ports logs checklist` (k=1) | `quickstart/08-7-server-check.md` |

Сервер для запросов `shell commands NN-` / `commands for step N` игнорирует `k` и отдаёт **все** файлы шага (у Flexisip их от 2 до 19) — см. `sol-agent-server/docs/PROJECT.md`.

## Поток

```
Чат с сервером → «Установить домен»
  → InstallerScreen: SSH-подключение + активный домен
  → about + 00-plan.md → шаги (InstallerPlanParser)
  → план построен → спрашивается <domain> (один раз, если ещё не задан)
  → pre-flight: факты среды → ServerResearchStore + карточка «Проверка окружения»
  → шаг (кнопка «Выполнить»):
      1) факты среды пересобираются и сохраняются
      2) precheck checkCommand в privilege-контексте → achieved → skipped («уже установлено»)
      3) команды шага заново читаются из RAG → плейсхолдеры → sudo → SSH (idle timeout 300 с без вывода)
      4) команда упала → перезапуск ВСЕХ RAG-команд шага с начала (до 20 попыток); LLM не вызывается
      5) финальная проверка checkCommand в том же контексте → completed/retried или failed
  → все шаги done → сессия очищается, показываются «приглашение» и «проверка поднятого сервера»
```

Факты среды сохраняются в `ServerResearchStore` (TTL 5 минут) и потом подмешиваются в промпт чата — см. `docs/RESEARCH_DIAGNOSTICS.md`.

## Проверка шага: три состояния (`CheckResult`)

- `achieved` (exit 0) → шаг `skipped`; если это повтор после `failed` — `completed` («проверка цели пройдена, шаг уже выполнен»).
- `notAchieved` → выполняются install-команды шага.
- `checkError` → шаг `failed`, установка **не запускается**, LLM не вызывается. Сюда попадают: exit 126/127, `permission denied`, `operation not permitted`, `command not found`, `sudo` требует пароль/терминал, `cannot connect to the docker daemon`, `could not resolve host`, исключение runner'а/SSH.

После install-команд `_verifyGoal` снова проверяет `checkCommand`: `notAchieved` → `failed` с описанием (checkCommand — предикат, его не «чинят»), `checkError` → `failed`.

## Привилегии

- `isRoot` определяется один раз на runner: `whoami == root` (в лог пишется `[Installer] isRoot=…`).
- `ExecutionContext.prepare` → `CommandPreparer.withSudoIfNeeded`: если не root и команда начинается с системной утилиты (`apt`, `apt-get`, `systemctl`, `tee`, `chmod`, `chown`, `useradd`…, `docker`, `docker-compose`, `podman`…) и не содержит `sudo` — добавляется `sudo `.
- precheck, install-команды, повтор и финальная проверка идут через **один и тот же** `ExecutionContext`.

## Ошибки и повторы

- Упала команда шага → `_handleFailure`: команды заново читаются из RAG и **весь набор выполняется с начала**; лимит — `kMaxLlmFixAttempts = 20` попыток на шаг. Исключения (таймаут/обрыв SSH) считаются ошибкой команды (`exitCode=-1`) и тоже уходят в повтор.
- **LLM в восстановлении не участвует.** `LlmFixService` / `InstallerLlmFixService`, `AgentPrompts.installerFixPrompt` и `LlmFixResponseParser` остались в коде как заготовка, но в потоке установки не вызываются: модель «улучшала» проверенные команды и ломала рецепт.
- Статус `fixing` выставляется на время повтора, `retried` — если шаг всё же завершился после повторов.

## Параметры и плейсхолдеры

- `InstallerParameterCatalog`: алиасы (`identity-domain`, `sip-domain`, `admin-host` → `domain`; `password`, `xmobile-admin-password` → `admin-password`), человекочитаемые подсказки/заголовки, парольные поля (имя содержит `password`), выбор `server-mode`: `vps` / `nat`.
- Валидация: `server-mode` ∈ {`vps`, `nat`}; `public-ip` — IPv4 или домен; IP-параметры — IPv4.
- `public-ip` по умолчанию берётся из `<domain>` (A-запись домена и так указывает на сервер); `private-ip` спрашивается только в режиме `nat`.
- Значения живут **только в памяти** процесса (кэш по профилю): на диск не пишутся; старые `installer_params_v1_<profileId>` вычищаются при загрузке.
- Неизвестные плейсхолдеры в тексте завершения заменяются на «—».

## Статусы шага и кнопки

`InstallerStepStatus`: `pending`, `running`, `completed`, `failed`, `skipped`, `fixing`, `retried`; `isDone` = `completed | skipped | retried`.

| Статус | Кнопки |
|---|---|
| `pending` | «Выполнить» |
| `completed` / `retried` / `skipped` | «Обновить» (force: precheck пропускается, команды перечитываются) |
| `failed` | «Повтор» + «Пропустить» |
| любой, пока шаг не выполняется | «Удалить» (с диалогом подтверждения) |

Пока нет SSH-подключения или идёт выполнение — кнопки шагов заблокированы.

## Персистентность и возобновление

- `InstallerStateStore` → `SharedPreferences`, ключ `installer_session_v2_<profileId>`: план и статусы шагов (команды — с исходными плейсхолдерами, пароли на диск не попадают). Ключ старого формата `installer_state_*` удаляется.
- При загрузке прерванные `running`/`fixing` считаются `pending`.
- При возобновлении: метаданные шагов (`title`, `checkCommand`) обновляются из свежей документации; изменился `checkCommand` → `skipped` сбрасывается в `pending`; `completed`/`skipped` перепроверяются на сервере — если компонент не найден (или проверка невыполнима), статус сбрасывается в `pending` с предупреждением.
- «Сбросить установку» (иконка в AppBar) очищает сессию и параметры и строит план заново.
- Когда все шаги `isDone` → сессия очищается, показываются уведомления из `completionText` и `verificationText`.

## Удаление шага

`uninstallStep`: команды из `quickstart/uninstall/NN-*.md` (RAG-запрос `uninstall remove commands for step N: <title>`), тот же privilege-контекст и те же плейсхолдеры; перед запуском — диалог «Удалить шаг N?». При ошибке — шаг `failed`; повторов и LLM нет.

## HITL

- Команды шага в установщике выполняются **без** per-command подтверждений (`confirmDangerous` возвращает `true`): страховка — детерминированный набор из документации, precheck/verify и лимит повторов.
- Подтверждения есть у удаления шага и сброса установки.

## Журнал на сервере

`ServerActionLogger` пишет в `~/.solagent/actions.log` строку
`<UTC-время> | install step N: <title> | <status> | <detail>` (для удаления — `remove step N: …`). Ошибки журналирования установку не ломают.

## История

- Раньше установщик был промптом агента (`installerPrompt`) с LLM-циклом и HITL на опасные tools — этой схемы больше нет.
- Почему появились `CheckResult` и `ExecutionContext` — `docs/INSTALLER_ARCHITECTURE_PROBLEM.md`.
- Связанные документы: `docs/RESEARCH_DIAGNOSTICS.md` (факты среды, режимы агента), `sol-agent-server/domains/README.md` (RAG-контракт домена: `00-plan.md`, `quickstart/`, валидатор).
