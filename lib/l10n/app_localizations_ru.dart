import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get app_name => 'SolAgent';

  @override
  String get serversNavTitle => 'Серверы';

  @override
  String get settings => 'Настройки';

  @override
  String get chat => 'Чат';

  @override
  String get send => 'Отправить';

  @override
  String get api_key => 'API-ключ';

  @override
  String get api_key_hint => 'Введите ваш API-ключ';

  @override
  String get model => 'Модель';

  @override
  String get model_hint => 'например, gpt-4o-mini, GigaChat';

  @override
  String get provider => 'Провайдер';

  @override
  String get provider_gigachat => 'GigaChat (Сбер)';

  @override
  String get provider_openai => 'OpenAI';

  @override
  String get provider_grok => 'Grok (xAI)';

  @override
  String get provider_openrouter => 'OpenRouter';

  @override
  String get provider_custom => 'Свой';

  @override
  String get base_url => 'Base URL';

  @override
  String get base_url_hint => 'Адрес API';

  @override
  String get domain => 'Домен';

  @override
  String get domain_hint => 'База знаний домена';

  @override
  String get theme => 'Тема';

  @override
  String get locale_system => 'Системный';

  @override
  String get theme_system => 'Системная';

  @override
  String get theme_light => 'Светлая';

  @override
  String get theme_dark => 'Тёмная';

  @override
  String get language => 'Язык';

  @override
  String get english => 'English';

  @override
  String get russian => 'Русский';

  @override
  String get enter_message => 'Введите сообщение...';

  @override
  String get no_messages => 'Сообщений пока нет';

  @override
  String get start_conversation => 'Начните разговор';

  @override
  String get error => 'Ошибка';

  @override
  String get unknown_error => 'Что-то пошло не так';

  @override
  String get invalid_api_key => 'Неверный API-ключ';

  @override
  String get save => 'Сохранить';

  @override
  String get saved => 'Сохранено';

  @override
  String get test_connection => 'Проверить соединение';

  @override
  String get connection_ok => 'Соединение успешно';

  @override
  String get connection_failed => 'Ошибка соединения';

  @override
  String get go_to_chat => 'Перейти в чат';

  @override
  String get chat_unavailable => 'Сначала настройте API';

  @override
  String get thinking => 'Думает...';

  @override
  String get clear_chat => 'Очистить чат';

  @override
  String get delete => 'Удалить';

  @override
  String get cancel => 'Отмена';

  @override
  String get confirm => 'Подтвердить';

  @override
  String get loading => 'Загрузка...';

  @override
  String get retry => 'Повторить';

  @override
  String get api_configuration => 'Настройка API';

  @override
  String get app_preferences => 'Настройки приложения';

  @override
  String get configure_first => 'Настройте LLM-провайдер, чтобы начать общение';

  @override
  String get api_configured => 'API настроен';

  @override
  String get api_not_configured => 'API не настроен';

  @override
  String get ready_to_chat => 'Готов к общению';

  @override
  String get vpn_warning => 'Возможно отключение VPN. Некоторые провайдеры недоступны из России.';

  @override
  String get copy => 'Копировать';

  @override
  String get copied_to_clipboard => 'Скопировано';

  @override
  String get attach_file => 'Прикрепить файл';

  @override
  String get attached_file => 'Прикреплённый файл';

  @override
  String get file_read_error => 'Не удалось прочитать файл';

  @override
  String get file_type_not_supported => 'Тип файла не поддерживается';

  @override
  String get backend_effective_url => 'URL бэкенда';

  @override
  String get backend_mode_debug => 'debug';

  @override
  String get backend_mode_release => 'release';

  @override
  String get use_retrieval => 'Использовать базу знаний (RAG)';

  @override
  String get use_retrieval_hint => 'Получать контекст из SolAgent-бэкенда перед отправкой в LLM';

  @override
  String get serversTitle => 'Серверы';

  @override
  String get serversEmpty => 'Нет серверов';

  @override
  String get serversEmptyHint => 'Добавьте первый сервер, нажав +';

  @override
  String get serversAddButton => 'Добавить сервер';

  @override
  String get serversLabelField => 'Метка';

  @override
  String get serversHostField => 'Хост';

  @override
  String get serversPortField => 'Порт';

  @override
  String get serversUsernameField => 'Имя пользователя';

  @override
  String get serversSshCommandField => 'Команда SSH (вставить)';

  @override
  String get serversSshCommandHint => 'ssh -l user 1.2.3.4';

  @override
  String get serversSshCommandPasteTooltip => 'Вставить из буфера';

  @override
  String get serversSshCommandParseError => 'Не удалось разобрать команду SSH';

  @override
  String get serversSshCommandNotSsh => 'Не найдена команда ssh (пример: ssh -l user 1.2.3.4)';

  @override
  String get serversSshCommandNoHost => 'В команде SSH не найден хост';

  @override
  String get serversSshCommandBadPort => 'Неверный порт в команде SSH';

  @override
  String serversSshCommandIgnoredOptions(String options) {
    return 'Неподдерживаемые опции пропущены: $options';
  }

  @override
  String get serversGenerateKeyButton => 'Сгенерировать SSH-ключ';

  @override
  String get serversCopyPublicKeyButton => 'Копировать';

  @override
  String get serversCopySuccess => 'Публичный ключ скопирован';

  @override
  String get serversAuthorizedKeysHint => 'Добавьте этот ключ в ~/.ssh/authorized_keys на сервере:';

  @override
  String get serversKeyGenerated => 'SSH-ключ сгенерирован';

  @override
  String get serversPublicKeyLabel => 'Публичный ключ:';

  @override
  String get serversDone => 'Готово';

  @override
  String get serversStorageError => 'Ошибка хранилища';

  @override
  String get serversStorageErrorHint => 'На Linux требуется libsecret (GNOME Keyring / KWallet) для безопасного хранения.\nУстановите: sudo apt install libsecret-1-dev';

  @override
  String serversGenerateError(String error) {
    return 'Не удалось сгенерировать ключ: $error';
  }

  @override
  String get terminalConnecting => 'Подключение...';

  @override
  String get terminalConnected => 'Подключено';

  @override
  String get terminalDisconnected => 'Отключено';

  @override
  String get terminalError => 'Ошибка терминала';

  @override
  String get terminalRetryButton => 'Повторить';

  @override
  String get terminalDisconnectButton => 'Отключить';

  @override
  String get terminalCopiedAll => 'Весь вывод скопирован';

  @override
  String get hostKeyDialogTitle => 'Проверка ключа хоста';

  @override
  String get hostKeyDialogFingerprintLabel => 'Fingerprint:';

  @override
  String get hostKeyDialogTrustButton => 'Доверять';

  @override
  String get hostKeyDialogCancelButton => 'Отмена';

  @override
  String get errorHostKeyNotTrusted => 'Ключ хоста не доверен';

  @override
  String get errorHostKeyMismatch => 'Несоответствие ключа хоста';

  @override
  String get errorConnectionFailed => 'Соединение не установлено';

  @override
  String get errorAuthFailed => 'Ошибка аутентификации';

  @override
  String get errorKeyNotFound => 'SSH-ключ не найден';

  @override
  String errorExternal(String message) {
    return '$message';
  }

  @override
  String get serversDeleteConfirmTitle => 'Удалить сервер';

  @override
  String get serversDeleteConfirmButton => 'Удалить';

  @override
  String get serversDeleteCancelButton => 'Отмена';

  @override
  String get serverTerminalTooltip => 'Открыть терминал';

  @override
  String serversLoadError(String error) {
    return 'Не удалось загрузить профили серверов: $error';
  }

  @override
  String get hostKeyDialogMessage => 'Ключ этого хоста ранее не был доверен. Доверять ему и подключиться?';

  @override
  String get hostKeyDialogChangedMessage => 'Ключ хоста изменился. Это может означать, что сервер был переустановлен. Доверять новому ключу?';

  @override
  String deleteConfirmMessage(String label) {
    return 'Удалить \"$label\"? SSH-ключ останется в защищённом хранилище.';
  }

  @override
  String get toggleKeyVisible => 'Показать публичный ключ';

  @override
  String get toggleKeyHidden => 'Скрыть ключ';

  @override
  String get bootstrapPasswordLabel => 'Пароль сервера';

  @override
  String get bootstrapPasswordHint => 'Пароль для SSH-аутентификации (пусто — использовать локальный SSH-ключ ~/.ssh/id_*)';

  @override
  String get bootstrapInstallKeyCheckbox => 'Сгенерировать ключ и установить на сервер';

  @override
  String get bootstrapInstalling => 'Установка ключа на сервер...';

  @override
  String get bootstrapVerifying => 'Проверка входа по ключу...';

  @override
  String get bootstrapSuccess => 'Ключ установлен успешно';

  @override
  String get bootstrapFailedTitle => 'Не удалось установить ключ';

  @override
  String get bootstrapAuthFailedMessage => 'Ошибка аутентификации. Проверьте пароль и попробуйте снова.';

  @override
  String get bootstrapVerifyFailedMessage => 'Проверка входа по ключу не удалась. Ключ мог быть установлен некорректно.';

  @override
  String get bootstrapPasswordRequired => 'Введите пароль сервера или добавьте локальный SSH-ключ (~/.ssh/id_*)';

  @override
  String get bootstrapPasswordRequiredMobile => 'Введите пароль сервера или добавьте публичный ключ вручную';

  @override
  String get bootstrapPasswordRequiredHintMobile => 'На телефоне нет локальных SSH-ключей (~/.ssh). Если пароля нет — добавьте публичный ключ приложения на сервер вручную: меню сервера → «Публичный ключ» → скопировать и дописать в ~/.ssh/authorized_keys.';

  @override
  String get bootstrapPasswordHintMobile => 'Пароль пользователя сервера (на телефоне без пароля ключ не установить — добавьте публичный ключ вручную)';

  @override
  String get bootstrapRetryButton => 'Повторить';

  @override
  String get bootstrapServerNoPasswordAuth => 'Этот сервер не поддерживает аутентификацию по паролю. Используйте ручную установку ключа.';

  @override
  String get bootstrapHelpTooltip => 'Почему не удаётся установить ключ';

  @override
  String get bootstrapHelpTitle => 'Установка ключа: почему не проходит';

  @override
  String get bootstrapHelpClose => 'Понятно';

  @override
  String get bootstrapAuthFailedHint => 'Частая причина — пароль пользователя заблокирован после переустановки сервера. Подробнее — по значку ⓘ.';

  @override
  String get bootstrapHelpBody => 'Пароль нужен только для первого входа, чтобы дописать ключ приложения в ~/.ssh/authorized_keys.\n\nСамая частая причина ошибки пароля (SSHAuthFailError / All authentication methods failed):\n• Пароль пользователя заблокирован после переустановки сервера/VM — на сервере команда passwd -S <user> покажет статус L. Разблокировать: sudo passwd -u <user> (пароль остаётся прежним).\n• Пароль не задан: sudo passwd <user>.\n• Неверный логин: проверьте имя пользователя (на сервере: getent passwd <user>).\n• Вход по паролю/PAM запрещён: на сервере нужно KbdInteractiveAuthentication yes или PasswordAuthentication yes (drop-in /etc/ssh/sshd_config.d/99-solagent.conf), затем sudo sshd -t && sudo systemctl restart ssh.\n\nСервер с OpenSSH 10.2 обычно не предлагает метод password — приложение само использует keyboard-interactive (PAM). Это нормально.\n\nЕсли пароля нет, но с компьютера вы заходите по SSH-ключу (desktop Linux/macOS/Windows): оставьте поле пароля пустым — приложение попробует локальные ключи ~/.ssh/id_*.\n\nAndroid/iOS: локальных ~/.ssh нет. Если пароля нет — задайте пароль (sudo passwd <user>) или добавьте публичный ключ приложения в ~/.ssh/authorized_keys (меню профиля → «Публичный ключ»).\n\nПроверка с компьютера:\nssh -o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive <user>@<host> true';

  @override
  String get reinstallKeyMenuItem => 'Переустановить ключ';

  @override
  String get hitlConfirmTitle => 'Подтверждение опасного действия';

  @override
  String get hitlApprove => 'Подтвердить';

  @override
  String get hitlReject => 'Отклонить';

  @override
  String get toolsDebugTitle => 'Отладка инструментов';

  @override
  String get toolsExecuteButton => 'Выполнить';

  @override
  String get toolsArgumentLabel => 'Аргументы';

  @override
  String get toolsResultLabel => 'Результат';

  @override
  String get toolsExitCodeLabel => 'Код выхода';

  @override
  String get toolsDurationLabel => 'Время';

  @override
  String get hitlDialogTitle => 'Подтверждение опасного действия';

  @override
  String get hitlDialogCommandLabel => 'Команда:';

  @override
  String get hitlDialogExecuteButton => 'Выполнить';

  @override
  String get hitlDialogCancelButton => 'Отмена';

  @override
  String get toolsOpenButton => 'Инструменты';

  @override
  String get toolsRunning => 'Выполняется...';

  @override
  String get helpTitle => 'Справка';

  @override
  String get helpWebsiteTitle => 'Сайт проекта и поддержка';

  @override
  String get helpWebsiteDesc => 'Официальный сайт SolPlatform: приложения, новости и поддержка проекта.';

  @override
  String get helpCloseButton => 'Закрыть';

  @override
  String get helpModesTitle => 'Два режима работы';

  @override
  String get helpModesLlmTitle => 'Чат с LLM';

  @override
  String get helpModesLlmDesc => 'Главный экран для вопросов «что такое», «как настроить», проверки LLM и RAG. Работает без сервера и SSH.';

  @override
  String get helpModesServersTitle => 'Серверы';

  @override
  String get helpModesServersDesc => 'Подключение к серверу, терминал, tools через чат с агентом. Требует SSH и поддерживает HITL.';

  @override
  String get helpAddServerTitle => 'Как добавить сервер';

  @override
  String get helpAddServerDesc => 'Экран «Серверы» → «Добавить сервер» → host/port/user + ключ (или bootstrap по паролю) → сохранить → иконка терминала (терминал) или иконка чата (агент для этого сервера).';

  @override
  String get helpRagTitle => 'Что такое RAG';

  @override
  String helpRagDesc(String domain) {
    return 'База знаний по домену ($domain). Отвечает на вопросы «как», «почему», «что такое». Работает и в обычном чате, и в чате с агентом.';
  }

  @override
  String get helpToolsTitle => 'Что такое tools и HITL';

  @override
  String get helpToolsDesc => 'Агент может выполнять команды на сервере: прочитать файл, статус сервиса, логи. Опасные (перезапись файла, перезапуск сервиса) — с подтверждением.';

  @override
  String get helpTroubleshootingTitle => 'Что делать, если что-то не работает';

  @override
  String get helpTroubleshootingLlm => 'Проверьте подключение LLM — в настройках укажите API-ключ и модель.';

  @override
  String get helpTroubleshootingRag => 'Проверьте RAG — спросите «что такое Flexisip». Если пусто, домен не проиндексирован.';

  @override
  String get helpTroubleshootingSsh => 'Проверьте SSH — откройте терминал. Если не подключается, проверьте ключ и host.';

  @override
  String agentChatTitle(String label) {
    return 'Чат с агентом — $label';
  }

  @override
  String get agentChatTooltip => 'Чат с агентом';

  @override
  String get agentChatInputHint => 'Спросите агента...';

  @override
  String get agentChatSendButton => 'Отправить';

  @override
  String get agentChatDisconnectButton => 'Отключиться';

  @override
  String get agentChatConnecting => 'Подключение...';

  @override
  String get agentChatConnected => 'Подключено';

  @override
  String get agentChatDisconnected => 'Отключено';

  @override
  String get agentChatError => 'Ошибка';

  @override
  String agentToolCallMessage(String toolName) {
    return 'Вызываю $toolName…';
  }

  @override
  String agentToolResultMessage(String toolName, String result) {
    return 'Результат $toolName:\n$result';
  }

  @override
  String get agentHitlTitle => 'Подтверждение опасного действия';

  @override
  String get agentHitlCommandLabel => 'Команда:';

  @override
  String get agentHitlStepLabel => 'Шаг:';

  @override
  String get agentHitlExecuteButton => 'Выполнить';

  @override
  String get agentHitlCancelButton => 'Отмена';

  @override
  String get agentHitlCancelledMessage => 'Пользователь отменил';

  @override
  String get agentFinalAnswerLabel => 'Ответ:';

  @override
  String get agentErrorPrefix => 'Ошибка';

  @override
  String get showDetails => 'Показать детали';

  @override
  String get hideDetails => 'Скрыть детали';

  @override
  String get logActionActionLabel => 'Действие';

  @override
  String get logActionCommandLabel => 'Команда';

  @override
  String get logActionSummaryLabel => 'Описание';

  @override
  String get logActionDescription => 'Записать действие в журнал на сервере (~/.solagent/actions.log). Используйте для фиксации важных действий: установка пакетов, изменение конфигураций, перезапуск сервисов.';

  @override
  String get readActionsLogNLabel => 'Количество записей';

  @override
  String get readActionsLogDescription => 'Прочитать последние N записей из журнала действий сервера (~/.solagent/actions.log). Используйте в начале сессии для понимания контекста предыдущих действий.';

  @override
  String get clearScreen => 'Очистить экран';

  @override
  String get clearHistory => 'Очистить историю чата';

  @override
  String get clearHistoryConfirmTitle => 'Очистить историю чата?';

  @override
  String clearHistoryConfirmMessage(String label) {
    return 'Удалить историю чата для сервера «$label»? Это действие необратимо.';
  }

  @override
  String get clearServerLog => 'Очистить журнал на сервере';

  @override
  String get clearServerLogConfirmTitle => 'Очистить журнал действий на сервере?';

  @override
  String clearServerLogConfirmMessage(String host) {
    return 'Удалить журнал действий на сервере «$host»? Агент потеряет контекст прошлых сессий. Это действие необратимо.';
  }

  @override
  String get clearConfirm => 'Удалить';

  @override
  String get clearCancel => 'Отмена';

  @override
  String get clearScreenTooltip => 'Очистить';

  @override
  String get clearServerLogSuccess => 'Журнал очищен';

  @override
  String clearServerLogError(String error) {
    return 'Не удалось очистить журнал: $error';
  }

  @override
  String attachmentExpiredMessage(String providerName) {
    return 'Файл из истории больше недоступен (провайдер: $providerName). Прикрепите файл заново.';
  }

  @override
  String get settingsTabGeneral => 'Общие';

  @override
  String get settingsTabDomains => 'Домены';

  @override
  String get settingsTabLlmProfiles => 'LLM-профили';

  @override
  String get domainsAddButton => 'Добавить домен';

  @override
  String get domainsEditTitle => 'Редактировать домен';

  @override
  String get domainsAddTitle => 'Добавить домен';

  @override
  String domainsDeleteConfirm(String name) {
    return 'Удалить домен «$name»?';
  }

  @override
  String get domainsEdit => 'Редактировать';

  @override
  String get domainsDelete => 'Удалить';

  @override
  String get domainsNameLabel => 'Отображаемое имя';

  @override
  String get domainsNameHint => 'например, Flexisip';

  @override
  String get domainsValueLabel => 'Значение (для /api/chat)';

  @override
  String get domainsValueHint => 'например, flexisip';

  @override
  String get domainsLlmProfileLabel => 'LLM-профиль';

  @override
  String get domainsLlmProfileNone => 'Нет';

  @override
  String get domainsSetActive => 'Сделать активным';

  @override
  String get domainsActiveLabel => 'Активный';

  @override
  String get domainsNoDomains => 'Нет доменов';

  @override
  String get domainsNoDomainsHint => 'Добавьте домен, чтобы начать использовать RAG';

  @override
  String get domainSaved => 'Домен сохранён';

  @override
  String get llmProfilesAddButton => 'Добавить профиль';

  @override
  String get llmProfilesEditTitle => 'Редактировать профиль';

  @override
  String get llmProfilesAddTitle => 'Добавить профиль';

  @override
  String llmProfilesDeleteConfirm(String name) {
    return 'Удалить профиль «$name»?';
  }

  @override
  String get llmProfilesEdit => 'Редактировать';

  @override
  String get llmProfilesDelete => 'Удалить';

  @override
  String llmProfilesDeleteInUse(String domains) {
    return 'Этот профиль используется доменами: $domains. Удаление не удалит профиль из доменов.';
  }

  @override
  String get profileSaved => 'Профиль сохранён';

  @override
  String get llmProfileNameLabel => 'Имя профиля';

  @override
  String get llmProfileNameHint => 'например, GigaChat-3-Ultra';

  @override
  String get llmProfileNameRequired => 'Введите имя профиля';

  @override
  String get llmProfileModelRequired => 'Введите модель';

  @override
  String get llmProfileClientIdRequired => 'Введите Client ID';

  @override
  String get llmProfileClientSecretRequired => 'Введите Client Secret';

  @override
  String get llmProfileApiKeyRequired => 'Введите API-ключ';

  @override
  String get llmProfileProviderLabel => 'Провайдер';

  @override
  String get llmProfileModelLabel => 'Модель';

  @override
  String get llmProfileApiKeyLabel => 'API-ключ';

  @override
  String get llmProfileApiKeyHint => 'sk-... или clientId:clientSecret для GigaChat';

  @override
  String get llmProfileGigaChatClientIdLabel => 'Client ID';

  @override
  String get llmProfileGigaChatClientSecretLabel => 'Client Secret';

  @override
  String get llmProfileGigaChatModelWarning => '⚠️ Для установки серверов (installer) используйте GigaChat-3-Pro или GigaChat-3-Ultra. Модели Lightning не надёжно работают с инструментами (tools) — могут допускать опечатки в командах.';

  @override
  String get llmProfileBaseUrlLabel => 'Base URL';

  @override
  String get llmProfileUseRetrievalLabel => 'Использовать retrieval (RAG)';

  @override
  String get llmProfilesNoProfiles => 'Нет профилей';

  @override
  String get llmProfilesNoProfilesHint => 'Добавьте LLM-профиль, чтобы подключиться к провайдеру';

  @override
  String get setupRequiredDomain => 'Активный домен не выбран';

  @override
  String get setupRequiredProfile => 'К домену не привязан LLM-профиль';

  @override
  String get setupRequiredNoKey => 'API-ключ не настроен — введите ключ в настройках LLM-профиля';

  @override
  String get setupRequiredMessage => 'Настройте домен и LLM-профиль в настройках перед отправкой сообщений.';

  @override
  String get setupRequiredGoToSettings => 'Перейти в настройки';

  @override
  String get refreshModelsTooltip => 'Обновить модели';

  @override
  String get refreshModelsLoading => 'Загрузка моделей...';

  @override
  String refreshModelsError(String error) {
    return 'Ошибка загрузки моделей: $error';
  }

  @override
  String get refreshModelsNoKey => 'Введите API-ключ для загрузки списка моделей';

  @override
  String get refreshModelsUnsupported => 'Список моделей недоступен для этого провайдера, введите модель вручную';

  @override
  String get activeDomainLabel => 'Домен';

  @override
  String get selectDomain => 'Выбрать домен';

  @override
  String get selectDomainTitle => 'Выберите домен';

  @override
  String get noDomainsConfigured => 'Нет доменов. Создайте в настройках.';

  @override
  String get noRagDomainName => 'Без RAG';

  @override
  String get useRetrievalLabel => 'Использовать базу знаний (RAG)';

  @override
  String get useRetrievalSubtitle => 'Обычный чат: подставляет контекст из БЗ. Чат с агентом: LLM вызывает retrieve_knowledge. Выключено — RAG нигде не используется, retrieve_knowledge недоступен.';

  @override
  String get agentInstallTooltip => 'Установить домен';

  @override
  String agentInstallStarting(Object domainName) {
    return 'Начинаю установку $domainName...';
  }

  @override
  String agentInstallStepsFound(Object count, Object domainName) {
    return 'Извлечено $count шагов установки для $domainName. Проверьте и выполните каждый шаг.';
  }

  @override
  String get agentInstallTitle => 'Шаги установки';

  @override
  String get agentInstallExit => 'Выйти';

  @override
  String get agentInstallExecuteStep => 'Выполнить';

  @override
  String get agentInstallRetry => 'Повтор';

  @override
  String get agentInstallUpdate => 'Обновить';

  @override
  String get agentInstallDelete => 'Удалить';

  @override
  String get agentInstallSkip => 'Пропустить';

  @override
  String agentInstallStepCompleted(Object step, Object title) {
    return 'Шаг $step: $title — выполнен успешно.';
  }

  @override
  String agentInstallStepSkippedAlreadyInstalled(Object step, Object title) {
    return 'Шаг $step: $title — уже установлено, пропущено.';
  }

  @override
  String agentInstallResumeBanner(Object pendingCount) {
    return 'Установка не завершена: $pendingCount шаг(ов). Продолжить?';
  }

  @override
  String get agentInstallResume => 'Продолжить';

  @override
  String get agentInstallClear => 'Очистить';

  @override
  String get agentInstallStatusCompleted => 'Выполнено';

  @override
  String get agentInstallStatusFailed => 'Ошибка';

  @override
  String get agentInstallStatusSkipped => 'Пропущено';

  @override
  String get agentInstallStatusFixing => 'LLM исправляет…';

  @override
  String get agentInstallStatusRetried => 'Исправлено LLM';

  @override
  String agentInstallRetryCommand(Object command) {
    return 'Повтор: $command';
  }

  @override
  String agentInstallSkippedReason(Object reason) {
    return 'Пропущено: $reason';
  }

  @override
  String agentInstallStoppedReason(Object reason) {
    return 'Остановлено: $reason';
  }

  @override
  String agentInstallLlmFixed(Object fixed_command) {
    return 'LLM fix: $fixed_command';
  }

  @override
  String get agentInstallShowAll => 'Показать всё';

  @override
  String get agentInstallCollapse => 'Свернуть';

  @override
  String get agentInstallOutputLabel => 'Вывод:';

  @override
  String get agentInstallLogLabel => 'Лог:';

  @override
  String get nopasswdCheckboxLabel => 'Настроить беспарольный sudo (NOPASSWD)';

  @override
  String get nopasswdCheckboxSubtitle => 'Позволяет выполнять команды через sudo без запроса пароля';

  @override
  String get nopasswdSetupSuccess => 'NOPASSWD sudo настроен успешно';

  @override
  String get nopasswdSetupError => 'Не удалось настроить NOPASSWD: требуется sudo-пароль';

  @override
  String get nopasswdSkippedRoot => 'NOPASSWD не нужен: вы под root';

  @override
  String get appUpdateCheckTitle => 'Проверить обновления';

  @override
  String get appUpdateCheckDesc => 'Проверить GitHub releases на новую версию SolAgent';

  @override
  String get appUpdateChecking => 'Проверка обновлений…';

  @override
  String get appUpdateUpToDate => 'У вас последняя версия';

  @override
  String get appUpdateStoreManaged => 'Обновлениями управляет магазин приложений';

  @override
  String appUpdateFailed(Object error) {
    return 'Не удалось проверить обновления: $error';
  }

  @override
  String get appUpdateAvailableTitle => 'Доступно обновление';

  @override
  String appUpdateAvailableMessage(Object version, Object current) {
    return 'Доступна версия $version (установлена: $current).';
  }

  @override
  String get appUpdateDownload => 'Обновить';

  @override
  String get appUpdateLater => 'Позже';

  @override
  String get appUpdateSkip => 'Пропустить эту версию';

  @override
  String get toolRunCommand => 'Команда на сервере';

  @override
  String get toolReadFile => 'Прочитать файл';

  @override
  String get toolWriteFile => 'Записать файл';

  @override
  String get toolSystemctlStatus => 'Статус сервиса';

  @override
  String get toolSystemctlRestart => 'Перезапустить сервис';

  @override
  String get toolGetLogs => 'Логи сервиса';

  @override
  String get toolCheckPorts => 'Проверить порты';

  @override
  String get toolValidateConfig => 'Проверить конфиг';

  @override
  String get toolRetrieveKnowledge => 'База знаний (RAG)';

  @override
  String get toolRequestUserInput => 'Запросить параметр у пользователя';

  @override
  String get sshAuthFailed => 'Неверный пароль. Проверьте настройки сервера.';

  @override
  String sshHostnameResolveFailed(String host) {
    return 'Не удалось разрешить hostname: $host. Проверьте подключение к интернету.';
  }

  @override
  String sshConnectionError(String error) {
    return 'Ошибка подключения: $error';
  }

  @override
  String get sshKeyParseFailed => 'Не удалось распознать SSH-ключ';

  @override
  String get sshAuthFailedUser => 'Неверный SSH-ключ или имя пользователя. Проверьте настройки сервера.';

  @override
  String installerRagCommandsLoadFailed(String error) {
    return 'Не удалось получить команды шага из RAG: $error';
  }

  @override
  String get installerRagCommandsNotFound => 'В документации шага не найдены shell-команды (```bash).';

  @override
  String installerStepCompletedSuccess(Object step, Object title) {
    return 'Шаг $step: $title — выполнен успешно.';
  }

  @override
  String installerStepCompletedLlmFixed(Object step, Object title) {
    return 'Шаг $step: $title — выполнен успешно (исправлено LLM).';
  }

  @override
  String installerUninstallCommandsLoadFailed(String error) {
    return 'Не удалось получить команды удаления шага из RAG: $error';
  }

  @override
  String get installerUninstallCommandsNotFound => 'В документации шага не найдены команды удаления (quickstart/uninstall).';

  @override
  String installerUninstallRemoving(Object step, Object title) {
    return 'Шаг $step: $title — удаление…';
  }

  @override
  String installerUninstallRemoved(Object step, Object title) {
    return 'Шаг $step: $title — удалён.';
  }

  @override
  String installerUninstallError(Object step, Object output) {
    return 'Шаг $step: ошибка удаления — $output';
  }

  @override
  String installerVerifyGoalNotAchievable(Object step, Object title, Object describe) {
    return 'Шаг $step «$title»: проверка цели невыполнима — $describe. Установка не запускалась, LLM не вызывался.';
  }

  @override
  String installerVerifyGoalFailed(Object step, Object title, Object describe) {
    return 'Шаг $step «$title»: команды выполнены, но проверка цели не прошла — $describe.';
  }

  @override
  String installerPrecheckPassed(Object step, Object title) {
    return 'Шаг $step: $title — проверка цели пройдена, шаг уже выполнен.';
  }

  @override
  String installerPrecheckAlreadyInstalled(Object step, Object title) {
    return 'Шаг $step: $title — уже установлено, пропущено.';
  }

  @override
  String installerPrecheckNotAchievable(Object step, Object title, Object describe) {
    return 'Шаг $step «$title»: проверка невыполнима — $describe. Установка не запускалась, LLM не вызывался.';
  }

  @override
  String installerCommandCancelled(Object step) {
    return 'Шаг $step: выполнение команды отменено пользователем.';
  }

  @override
  String installerLlmFixLimitExceeded(Object output) {
    return 'LLM fix: исчерпан лимит 20 попыток исправления. Последняя ошибка: $output. Исправьте вручную или нажмите «Повтор».';
  }

  @override
  String installerStepRagLoadFailed(String error) {
    return 'Не удалось получить команды шага из RAG: $error';
  }

  @override
  String get publicKeyDialogTitle => 'Публичный ключ';

  @override
  String get publicKeyDialogHint => 'Добавьте эту строку в ~/.ssh/authorized_keys на сервере (если нет пароля для bootstrap).';

  @override
  String get domainCannotBeDeleted => 'Этот домен нельзя удалить';

  @override
  String get select => 'Выбрать';

  @override
  String get done => 'Готово';

  @override
  String uninstallStepConfirmTitle(Object step) {
    return 'Удалить шаг $step?';
  }

  @override
  String uninstallStepConfirmMessage(Object title) {
    return 'Будут выполнены команды удаления для «$title». Настройки и данные шага будут удалены.';
  }

  @override
  String get resetInstallConfirmTitle => 'Сбросить установку?';

  @override
  String get resetInstallConfirmMessage => 'Текущее состояние шагов и введённые параметры будут сброшены.';

  @override
  String get resetInstallButton => 'Сбросить';

  @override
  String get installerLoadingPlan => 'Загрузка плана установки из RAG…';

  @override
  String get installerLoadErrorFallback => 'Не удалось загрузить план установки';

  @override
  String get environmentCheckTitle => 'Проверка окружения';

  @override
  String get installerRetryButton => 'Повторить';

  @override
  String get installerParamDialogCancel => 'Отмена';

  @override
  String paramNotSet(String name) {
    return 'Параметр <\$name> не задан';
  }

  @override
  String paramServerModeInvalid(String value) {
    return 'Параметр <server-mode> должен быть vps или nat; получено: \$value';
  }

  @override
  String paramAddressInvalid(String name, String expected, String value) {
    return 'Параметр <\$name> должен быть: \$expected; получено: \$value';
  }

  @override
  String get paramPublicIpHint => 'IPv4 или домен (например, sip.solplatform.pro)';

  @override
  String get paramPrivateIpHint => 'IPv4-адрес (например, 153.51.182.155)';

  @override
  String get modelsUnexpectedFormat => 'Неожиданный формат ответа от провайдера';

  @override
  String modelsAccessDenied(String endpoint) {
    return 'Доступ запрещён для \$endpoint. Проверьте API-ключ.';
  }

  @override
  String modelsEndpointNotFound(String endpoint) {
    return 'Эндпоинт моделей не найден на \$endpoint';
  }

  @override
  String modelsTooManyRequests(String endpoint) {
    return 'Слишком много запросов к \$endpoint. Попробуйте позже.';
  }

  @override
  String modelsConnectionFailed(String endpoint) {
    return 'Не удалось подключиться к \$endpoint. Проверьте интернет-соединение.';
  }

  @override
  String modelsRequestError(String endpoint, String error) {
    return 'Ошибка при запросе моделей с \$endpoint: \$error';
  }

  @override
  String terminalPasteResult(String text) {
    return 'Вставлено: $text';
  }

  @override
  String serversGenericError(String error) {
    return 'Ошибка: \$error';
  }

  @override
  String get serverPublicKeyMenuItem => 'Публичный ключ';

  @override
  String get bannerConnecting => 'Подключение к серверу…';

  @override
  String bannerConnectionError(String error) {
    return 'Ошибка подключения: $error';
  }

  @override
  String get bannerDisconnected => 'Нет подключения к серверу';

  @override
  String paramRequiredTitle(String field) {
    return 'Требуется параметр: $field';
  }

  @override
  String get orEnterAnswer => 'Или введите свой ответ:';

  @override
  String get customAnswerHint => 'Свой ответ...';

  @override
  String get passwordHint => 'Пароль (без одинарных кавычек)';

  @override
  String get installerStepPending => 'Ожидает';

  @override
  String get installerStepRunning => 'Выполняется…';

  @override
  String get installerParamDomainTitle => 'Домен сервера';

  @override
  String get installerParamDomainPrompt => 'Identity-домен сервера (например, sip.solplatform.pro) — на него выпускается TLS-сертификат и настраивается обменник.';

  @override
  String get installerParamServerModeTitle => 'Режим сервера (VPS / NAT)';

  @override
  String get installerParamServerModePrompt => 'Выберите режим сервера: обычный VPS с публичным IP (TURN external-ip=публичный IP) или сервер за NAT (TURN external-ip=публичный IP/private IP).';

  @override
  String get installerParamPublicIpTitle => 'Публичный адрес (IPv4 или домен)';

  @override
  String get installerParamPublicIpPrompt => 'Публичный адрес сервера: IPv4 или домен (например, sip.solplatform.pro). Домен нужен для SSL/TLS-сертификата.';

  @override
  String get installerParamPrivateIpTitle => 'Приватный IPv4 (NAT)';

  @override
  String get installerParamPrivateIpPrompt => 'Приватный IPv4 сервера в локальной сети/NAT (например, 10.130.0.10).';

  @override
  String get installerParamAppPasswordTitle => 'Пароль MySQL xmobile_sip';

  @override
  String get installerParamAppPasswordPrompt => 'Придумайте пароль пользователя MySQL xmobile_sip (Admin/приложение).';

  @override
  String get installerParamFlexisipPasswordTitle => 'Пароль MySQL (Flexisip / xmobile-admin)';

  @override
  String get installerParamFlexisipPasswordPrompt => 'Придумайте пароль MySQL-пользователей (xmobile_sip и flexisip) — он нужен Flexisip и DSN xmobile-admin.';

  @override
  String get installerParamAdminPasswordTitle => 'Пароль администратора xmobile-admin';

  @override
  String get installerParamAdminPasswordPrompt => 'Придумайте пароль администратора xmobile-admin (логин admin) — он же используется для входа в клиент SolSIP.';

  @override
  String get installerParamAdminUrlTitle => 'URL xmobile-admin';

  @override
  String get installerParamAdminUrlPrompt => 'URL xmobile-admin (например, https://<domain>:8092).';

  @override
  String installerParamUnknownTitle(String name) {
    return 'Параметр $name';
  }

  @override
  String installerParamUnknownPrompt(String name) {
    return 'Значение параметра <$name>.';
  }

  @override
  String get installerParamVpsChoice => 'Обычный VPS (публичный IP, без NAT)';

  @override
  String get installerParamNatChoice => 'За NAT (private IP; TURN external-ip=public/private)';

  @override
  String get installerParamEmptyValue => 'Значение не может быть пустым';

  @override
  String get installerParamPublicIpInvalid => 'Укажите IPv4 или домен (например, sip.solplatform.pro)';

  @override
  String get installerParamPrivateIpInvalid => 'Нужен IPv4-адрес вида 153.51.182.155';

  @override
  String installerDialogTitle(String domainName) {
    return 'Установка: $domainName';
  }

  @override
  String get installerDomainOnly => 'Установка домена';

  @override
  String get installerResetTooltip => 'Сбросить установку';

  @override
  String installerEnvironmentUpdated(String stamp) {
    return 'обновлено $stamp';
  }

  @override
  String installerNoticesTitle(int count) {
    return 'Справка и сообщения ($count)';
  }

  @override
  String installerCommandsLabel(int count) {
    return 'Команды ($count)';
  }

  @override
  String installerOutputLines(int count) {
    return '($count строк)';
  }

  @override
  String installerParamLabel(String name) {
    return 'Параметр <$name>';
  }
}
