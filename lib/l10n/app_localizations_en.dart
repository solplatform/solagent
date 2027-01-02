import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get app_name => 'SolAgent';

  @override
  String get serversNavTitle => 'Servers';

  @override
  String get settings => 'Settings';

  @override
  String get chat => 'Chat';

  @override
  String get send => 'Send';

  @override
  String get api_key => 'API Key';

  @override
  String get api_key_hint => 'Enter your API key';

  @override
  String get model => 'Model';

  @override
  String get model_hint => 'e.g. gpt-4o-mini, GigaChat';

  @override
  String get provider => 'Provider';

  @override
  String get provider_gigachat => 'GigaChat (Sber)';

  @override
  String get provider_openai => 'OpenAI';

  @override
  String get provider_grok => 'Grok (xAI)';

  @override
  String get provider_openrouter => 'OpenRouter';

  @override
  String get provider_custom => 'Custom';

  @override
  String get base_url => 'Base URL';

  @override
  String get base_url_hint => 'API endpoint';

  @override
  String get domain => 'Domain';

  @override
  String get domain_hint => 'Knowledge base domain';

  @override
  String get theme => 'Theme';

  @override
  String get locale_system => 'System';

  @override
  String get theme_system => 'System';

  @override
  String get theme_light => 'Light';

  @override
  String get theme_dark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get english => 'English';

  @override
  String get russian => 'Russian';

  @override
  String get enter_message => 'Type a message...';

  @override
  String get no_messages => 'No messages yet';

  @override
  String get start_conversation => 'Start a conversation';

  @override
  String get error => 'Error';

  @override
  String get unknown_error => 'Something went wrong';

  @override
  String get invalid_api_key => 'Invalid API key';

  @override
  String get save => 'Save';

  @override
  String get saved => 'Saved';

  @override
  String get test_connection => 'Test connection';

  @override
  String get connection_ok => 'Connection OK';

  @override
  String get connection_failed => 'Connection failed';

  @override
  String get go_to_chat => 'Go to Chat';

  @override
  String get chat_unavailable => 'Configure API first';

  @override
  String get thinking => 'Thinking...';

  @override
  String get clear_chat => 'Clear chat';

  @override
  String get delete => 'Delete';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get loading => 'Loading...';

  @override
  String get retry => 'Retry';

  @override
  String get api_configuration => 'API Configuration';

  @override
  String get app_preferences => 'App Preferences';

  @override
  String get configure_first => 'Configure your LLM provider to start chatting';

  @override
  String get api_configured => 'API Configured';

  @override
  String get api_not_configured => 'API Not Configured';

  @override
  String get ready_to_chat => 'Ready to chat';

  @override
  String get vpn_warning => 'Possible VPN disconnect. Some providers are unavailable from Russia.';

  @override
  String get copy => 'Copy';

  @override
  String get copied_to_clipboard => 'Copied to clipboard';

  @override
  String get attach_file => 'Attach file';

  @override
  String get attached_file => 'Attached file';

  @override
  String get file_read_error => 'Could not read file';

  @override
  String get file_type_not_supported => 'File type not supported';

  @override
  String get backend_effective_url => 'Backend URL';

  @override
  String get backend_mode_debug => 'debug';

  @override
  String get backend_mode_release => 'release';

  @override
  String get use_retrieval => 'Use knowledge base (RAG)';

  @override
  String get use_retrieval_hint => 'Fetch context from SolAgent backend before sending to LLM';

  @override
  String get serversTitle => 'Servers';

  @override
  String get serversEmpty => 'No servers';

  @override
  String get serversEmptyHint => 'Add your first server by tapping +';

  @override
  String get serversAddButton => 'Add server';

  @override
  String get serversLabelField => 'Label';

  @override
  String get serversHostField => 'Host';

  @override
  String get serversPortField => 'Port';

  @override
  String get serversUsernameField => 'Username';

  @override
  String get serversSshCommandField => 'SSH command (paste)';

  @override
  String get serversSshCommandHint => 'ssh -l user 1.2.3.4';

  @override
  String get serversSshCommandPasteTooltip => 'Paste from clipboard';

  @override
  String get serversSshCommandParseError => 'Could not parse SSH command';

  @override
  String get serversSshCommandNotSsh => 'No ssh command found (example: ssh -l user 1.2.3.4)';

  @override
  String get serversSshCommandNoHost => 'No host found in SSH command';

  @override
  String get serversSshCommandBadPort => 'Invalid port in SSH command';

  @override
  String serversSshCommandIgnoredOptions(String options) {
    return 'Unsupported options ignored: $options';
  }

  @override
  String get serversGenerateKeyButton => 'Generate SSH key';

  @override
  String get serversCopyPublicKeyButton => 'Copy';

  @override
  String get serversCopySuccess => 'Public key copied';

  @override
  String get serversAuthorizedKeysHint => 'Add this key to ~/.ssh/authorized_keys on the server:';

  @override
  String get serversKeyGenerated => 'SSH key generated';

  @override
  String get serversPublicKeyLabel => 'Public key:';

  @override
  String get serversDone => 'Done';

  @override
  String get serversStorageError => 'Storage error';

  @override
  String get serversStorageErrorHint => 'On Linux, libsecret (GNOME Keyring / KWallet) is required for secure storage.\nInstall: sudo apt install libsecret-1-dev';

  @override
  String serversGenerateError(String error) {
    return 'Failed to generate key: $error';
  }

  @override
  String get terminalConnecting => 'Connecting...';

  @override
  String get terminalConnected => 'Connected';

  @override
  String get terminalDisconnected => 'Disconnected';

  @override
  String get terminalError => 'Terminal error';

  @override
  String get terminalRetryButton => 'Retry';

  @override
  String get terminalDisconnectButton => 'Disconnect';

  @override
  String get terminalCopiedAll => 'Output copied to clipboard';

  @override
  String get hostKeyDialogTitle => 'Host key verification';

  @override
  String get hostKeyDialogFingerprintLabel => 'Fingerprint:';

  @override
  String get hostKeyDialogTrustButton => 'Trust';

  @override
  String get hostKeyDialogCancelButton => 'Cancel';

  @override
  String get errorHostKeyNotTrusted => 'Host key not trusted';

  @override
  String get errorHostKeyMismatch => 'Host key mismatch';

  @override
  String get errorConnectionFailed => 'Connection failed';

  @override
  String get errorAuthFailed => 'Authentication failed';

  @override
  String get errorKeyNotFound => 'SSH key not found';

  @override
  String errorExternal(String message) {
    return '$message';
  }

  @override
  String get serversDeleteConfirmTitle => 'Delete server';

  @override
  String get serversDeleteConfirmButton => 'Delete';

  @override
  String get serversDeleteCancelButton => 'Cancel';

  @override
  String get serverTerminalTooltip => 'Open terminal';

  @override
  String serversLoadError(String error) {
    return 'Failed to load server profiles: $error';
  }

  @override
  String get hostKeyDialogMessage => 'This host key is not previously trusted. Do you want to trust it and connect?';

  @override
  String get hostKeyDialogChangedMessage => 'The host key has changed. This may indicate the server was reinstalled. Trust the new key?';

  @override
  String deleteConfirmMessage(String label) {
    return 'Delete \"$label\"? This will not remove the SSH key from secure storage.';
  }

  @override
  String get toggleKeyVisible => 'Show public key';

  @override
  String get toggleKeyHidden => 'Hide key';

  @override
  String get bootstrapPasswordLabel => 'Server password';

  @override
  String get bootstrapPasswordHint => 'Password for SSH authentication (leave empty to use local SSH key ~/.ssh/id_*)';

  @override
  String get bootstrapInstallKeyCheckbox => 'Generate key and install on server';

  @override
  String get bootstrapInstalling => 'Installing key on server...';

  @override
  String get bootstrapVerifying => 'Verifying key login...';

  @override
  String get bootstrapSuccess => 'Key installed successfully';

  @override
  String get bootstrapFailedTitle => 'Key installation failed';

  @override
  String get bootstrapAuthFailedMessage => 'Authentication failed. Check the password and try again.';

  @override
  String get bootstrapVerifyFailedMessage => 'Key login verification failed. The key may not have been installed correctly.';

  @override
  String get bootstrapPasswordRequired => 'Enter the server password or add a local SSH key (~/.ssh/id_*)';

  @override
  String get bootstrapPasswordRequiredMobile => 'Enter the server password or add the app public key manually';

  @override
  String get bootstrapPasswordRequiredHintMobile => 'A phone has no local SSH keys (~/.ssh). If the user has no password, add the app public key on the server manually: server menu → \"Public key\" → copy it into ~/.ssh/authorized_keys.';

  @override
  String get bootstrapPasswordHintMobile => 'Server user password (on a phone the key cannot be installed without a password — add the public key manually)';

  @override
  String get bootstrapRetryButton => 'Retry';

  @override
  String get bootstrapServerNoPasswordAuth => 'This server does not support password authentication. Use manual key installation instead.';

  @override
  String get bootstrapHelpTooltip => 'Why key installation fails';

  @override
  String get bootstrapHelpTitle => 'Key installation: why it fails';

  @override
  String get bootstrapHelpClose => 'Got it';

  @override
  String get bootstrapAuthFailedHint => 'Common cause: the user password is locked after a server reinstall. Tap ⓘ for details.';

  @override
  String get bootstrapHelpBody => 'A password is needed only for the first login to append the app key to ~/.ssh/authorized_keys.\n\nMost common cause of password failure (SSHAuthFailError / All authentication methods failed):\n• The user password is locked after server/VM reinstall — on the server passwd -S <user> shows status L. Unlock: sudo passwd -u <user> (the password stays the same).\n• No password is set: sudo passwd <user>.\n• Wrong username: check the actual user (on the server: getent passwd <user>).\n• Password/PAM login is disabled: the server needs KbdInteractiveAuthentication yes or PasswordAuthentication yes (drop-in /etc/ssh/sshd_config.d/99-solagent.conf), then sudo sshd -t && sudo systemctl restart ssh.\n\nOpenSSH 10.2 usually does not offer the password method — the app automatically uses keyboard-interactive (PAM). This is normal.\n\nIf there is no password but you log in by SSH key from a desktop (Linux/macOS/Windows): leave the password field empty — the app will try local keys ~/.ssh/id_*.\n\nAndroid/iOS: there is no local ~/.ssh. If there is no password — set one (sudo passwd <user>) or add the app public key to ~/.ssh/authorized_keys (profile menu → Public key).\n\nCheck from a computer:\nssh -o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive <user>@<host> true';

  @override
  String get reinstallKeyMenuItem => 'Reinstall key';

  @override
  String get hitlConfirmTitle => 'Confirm Dangerous Action';

  @override
  String get hitlApprove => 'Approve';

  @override
  String get hitlReject => 'Reject';

  @override
  String get toolsDebugTitle => 'Tools Debug';

  @override
  String get toolsExecuteButton => 'Execute';

  @override
  String get toolsArgumentLabel => 'Arguments';

  @override
  String get toolsResultLabel => 'Result';

  @override
  String get toolsExitCodeLabel => 'Exit Code';

  @override
  String get toolsDurationLabel => 'Duration';

  @override
  String get hitlDialogTitle => 'Confirm Dangerous Action';

  @override
  String get hitlDialogCommandLabel => 'Command:';

  @override
  String get hitlDialogExecuteButton => 'Execute';

  @override
  String get hitlDialogCancelButton => 'Cancel';

  @override
  String get toolsOpenButton => 'Tools';

  @override
  String get toolsRunning => 'Running...';

  @override
  String get helpTitle => 'Help';

  @override
  String get helpWebsiteTitle => 'Project website & support';

  @override
  String get helpWebsiteDesc => 'Official SolPlatform website: apps, news and project support.';

  @override
  String get helpCloseButton => 'Close';

  @override
  String get helpModesTitle => 'Two Work Modes';

  @override
  String get helpModesLlmTitle => 'Chat with LLM';

  @override
  String get helpModesLlmDesc => 'Main screen for questions like \"what is\", \"how to configure\", and checking LLM and RAG. Works without a server or SSH.';

  @override
  String get helpModesServersTitle => 'Servers';

  @override
  String get helpModesServersDesc => 'Connect to a server, use the terminal, and run tools via chat with the agent. Requires SSH and supports HITL.';

  @override
  String get helpAddServerTitle => 'How to Add a Server';

  @override
  String get helpAddServerDesc => 'Go to \"Servers\" → \"Add server\". Enter host/port/user + SSH key (or bootstrap with password). Save, then use the terminal icon or chat icon for the agent on this server.';

  @override
  String get helpRagTitle => 'What is RAG';

  @override
  String helpRagDesc(String domain) {
    return 'A knowledge base for your domain ($domain). Answers \"how\", \"why\", and \"what is\" questions. Works in both regular chat and agent chat.';
  }

  @override
  String get helpToolsTitle => 'What are Tools and HITL';

  @override
  String get helpToolsDesc => 'The agent can run commands on the server: read files, check service status, view logs. Dangerous actions (overwriting files, restarting services) require your confirmation (HITL).';

  @override
  String get helpTroubleshootingTitle => 'Troubleshooting';

  @override
  String get helpTroubleshootingLlm => 'LLM not working? Check your API settings in Settings.';

  @override
  String get helpTroubleshootingRag => 'RAG empty? Try asking \"what is Flexisip\". If no result, the domain is not indexed yet.';

  @override
  String get helpTroubleshootingSsh => 'SSH not connecting? Check the terminal. If it fails, verify the SSH key and host.';

  @override
  String agentChatTitle(String label) {
    return 'Agent Chat — $label';
  }

  @override
  String get agentChatTooltip => 'Chat with agent';

  @override
  String get agentChatInputHint => 'Ask the agent...';

  @override
  String get agentChatSendButton => 'Send';

  @override
  String get agentChatDisconnectButton => 'Disconnect';

  @override
  String get agentChatConnecting => 'Connecting...';

  @override
  String get agentChatConnected => 'Connected';

  @override
  String get agentChatDisconnected => 'Disconnected';

  @override
  String get agentChatError => 'Error';

  @override
  String agentToolCallMessage(String toolName) {
    return 'Calling $toolName…';
  }

  @override
  String agentToolResultMessage(String toolName, String result) {
    return '$toolName result:\n$result';
  }

  @override
  String get agentHitlTitle => 'Confirm Dangerous Action';

  @override
  String get agentHitlCommandLabel => 'Command:';

  @override
  String get agentHitlStepLabel => 'Step:';

  @override
  String get agentHitlExecuteButton => 'Execute';

  @override
  String get agentHitlCancelButton => 'Cancel';

  @override
  String get agentHitlCancelledMessage => 'User cancelled';

  @override
  String get agentFinalAnswerLabel => 'Answer:';

  @override
  String get agentErrorPrefix => 'Error';

  @override
  String get showDetails => 'Show details';

  @override
  String get hideDetails => 'Hide details';

  @override
  String get logActionActionLabel => 'Action';

  @override
  String get logActionCommandLabel => 'Command';

  @override
  String get logActionSummaryLabel => 'Summary';

  @override
  String get logActionDescription => 'Log an action to the server\'s action journal (~/.solagent/actions.log). Use for recording important actions: package installations, configuration changes, service restarts.';

  @override
  String get readActionsLogNLabel => 'Number of entries';

  @override
  String get readActionsLogDescription => 'Read the last N entries from the server\'s action journal (~/.solagent/actions.log). Use at the start of a session to understand context of previous actions.';

  @override
  String get clearScreen => 'Clear screen';

  @override
  String get clearHistory => 'Clear chat history';

  @override
  String get clearHistoryConfirmTitle => 'Clear chat history?';

  @override
  String clearHistoryConfirmMessage(String label) {
    return 'Delete chat history for $label? This cannot be undone.';
  }

  @override
  String get clearServerLog => 'Clear server log';

  @override
  String get clearServerLogConfirmTitle => 'Clear server action log?';

  @override
  String clearServerLogConfirmMessage(String host) {
    return 'Delete the action journal on server $host? The agent will lose context from previous sessions. This cannot be undone.';
  }

  @override
  String get clearConfirm => 'Clear';

  @override
  String get clearCancel => 'Cancel';

  @override
  String get clearScreenTooltip => 'Clear';

  @override
  String get clearServerLogSuccess => 'Server log cleared';

  @override
  String clearServerLogError(String error) {
    return 'Failed to clear server log: $error';
  }

  @override
  String attachmentExpiredMessage(String providerName) {
    return 'File from history is no longer available (provider: $providerName). Please attach the file again.';
  }

  @override
  String get settingsTabGeneral => 'General';

  @override
  String get settingsTabDomains => 'Domains';

  @override
  String get settingsTabLlmProfiles => 'LLM Profiles';

  @override
  String get domainsAddButton => 'Add domain';

  @override
  String get domainsEditTitle => 'Edit domain';

  @override
  String get domainsAddTitle => 'Add domain';

  @override
  String domainsDeleteConfirm(String name) {
    return 'Delete domain \"$name\"?';
  }

  @override
  String get domainsEdit => 'Edit';

  @override
  String get domainsDelete => 'Delete';

  @override
  String get domainsNameLabel => 'Display name';

  @override
  String get domainsNameHint => 'e.g. Flexisip';

  @override
  String get domainsValueLabel => 'Value (for /api/chat)';

  @override
  String get domainsValueHint => 'e.g. flexisip';

  @override
  String get domainsLlmProfileLabel => 'LLM Profile';

  @override
  String get domainsLlmProfileNone => 'None';

  @override
  String get domainsSetActive => 'Set as active';

  @override
  String get domainsActiveLabel => 'Active';

  @override
  String get domainsNoDomains => 'No domains yet';

  @override
  String get domainsNoDomainsHint => 'Add a domain to start using RAG';

  @override
  String get domainSaved => 'Domain saved';

  @override
  String get llmProfilesAddButton => 'Add profile';

  @override
  String get llmProfilesEditTitle => 'Edit profile';

  @override
  String get llmProfilesAddTitle => 'Add profile';

  @override
  String llmProfilesDeleteConfirm(String name) {
    return 'Delete profile \"$name\"?';
  }

  @override
  String get llmProfilesEdit => 'Edit';

  @override
  String get llmProfilesDelete => 'Delete';

  @override
  String llmProfilesDeleteInUse(String domains) {
    return 'This profile is used by: $domains. Deleting will not remove the profile from domains.';
  }

  @override
  String get profileSaved => 'Profile saved';

  @override
  String get llmProfileNameLabel => 'Profile name';

  @override
  String get llmProfileNameHint => 'e.g. GigaChat-3-Ultra';

  @override
  String get llmProfileNameRequired => 'Profile name is required';

  @override
  String get llmProfileModelRequired => 'Model is required';

  @override
  String get llmProfileClientIdRequired => 'Client ID is required';

  @override
  String get llmProfileClientSecretRequired => 'Client Secret is required';

  @override
  String get llmProfileApiKeyRequired => 'API key is required';

  @override
  String get llmProfileProviderLabel => 'Provider';

  @override
  String get llmProfileModelLabel => 'Model';

  @override
  String get llmProfileApiKeyLabel => 'API Key';

  @override
  String get llmProfileApiKeyHint => 'sk-... or clientId:clientSecret for GigaChat';

  @override
  String get llmProfileGigaChatClientIdLabel => 'Client ID';

  @override
  String get llmProfileGigaChatClientSecretLabel => 'Client Secret';

  @override
  String get llmProfileGigaChatModelWarning => '⚠️ For server installation (installer) use GigaChat-3-Pro or GigaChat-3-Ultra. Lightning models work unreliably with tools (tools) — may introduce typos in commands.';

  @override
  String get llmProfileBaseUrlLabel => 'Base URL';

  @override
  String get llmProfileUseRetrievalLabel => 'Use retrieval (RAG)';

  @override
  String get llmProfilesNoProfiles => 'No profiles yet';

  @override
  String get llmProfilesNoProfilesHint => 'Add an LLM profile to connect to a provider';

  @override
  String get setupRequiredDomain => 'No active domain selected';

  @override
  String get setupRequiredProfile => 'No LLM profile linked to domain';

  @override
  String get setupRequiredNoKey => 'API key not configured — enter a key in LLM profile settings';

  @override
  String get setupRequiredMessage => 'Configure a domain and LLM profile in Settings before sending messages.';

  @override
  String get setupRequiredGoToSettings => 'Go to Settings';

  @override
  String get refreshModelsTooltip => 'Refresh models';

  @override
  String get refreshModelsLoading => 'Loading models...';

  @override
  String refreshModelsError(String error) {
    return 'Error loading models: $error';
  }

  @override
  String get refreshModelsNoKey => 'Enter an API key to load the models list';

  @override
  String get refreshModelsUnsupported => 'Models list is unavailable for this provider, enter the model manually';

  @override
  String get activeDomainLabel => 'Domain';

  @override
  String get selectDomain => 'Select domain';

  @override
  String get selectDomainTitle => 'Select a domain';

  @override
  String get noDomainsConfigured => 'No domains configured. Create one in Settings.';

  @override
  String get noRagDomainName => 'No RAG';

  @override
  String get useRetrievalLabel => 'Use knowledge base (RAG)';

  @override
  String get useRetrievalSubtitle => 'Regular chat: injects KB context. Agent chat: LLM can call retrieve_knowledge. Disabled — no RAG anywhere, retrieve_knowledge unavailable in agent chat.';

  @override
  String get agentInstallTooltip => 'Install domain';

  @override
  String agentInstallStarting(Object domainName) {
    return 'Starting installation of $domainName...';
  }

  @override
  String agentInstallStepsFound(Object count, Object domainName) {
    return '$count installation steps extracted for $domainName. Review and execute each step.';
  }

  @override
  String get agentInstallTitle => 'Installation Steps';

  @override
  String get agentInstallExit => 'Exit';

  @override
  String get agentInstallExecuteStep => 'Execute';

  @override
  String get agentInstallRetry => 'Retry';

  @override
  String get agentInstallUpdate => 'Update';

  @override
  String get agentInstallDelete => 'Delete';

  @override
  String get agentInstallSkip => 'Skip';

  @override
  String agentInstallStepCompleted(Object step, Object title) {
    return 'Step $step: $title — completed successfully.';
  }

  @override
  String agentInstallStepSkippedAlreadyInstalled(Object step, Object title) {
    return 'Step $step: $title — already installed, skipped.';
  }

  @override
  String agentInstallResumeBanner(Object pendingCount) {
    return 'Installation incomplete: $pendingCount step(s) remaining. Resume?';
  }

  @override
  String get agentInstallResume => 'Resume';

  @override
  String get agentInstallClear => 'Clear';

  @override
  String get agentInstallStatusCompleted => 'Completed';

  @override
  String get agentInstallStatusFailed => 'Error';

  @override
  String get agentInstallStatusSkipped => 'Skipped';

  @override
  String get agentInstallStatusFixing => 'LLM fixing…';

  @override
  String get agentInstallStatusRetried => 'Fixed by LLM';

  @override
  String agentInstallRetryCommand(Object command) {
    return 'Retry: $command';
  }

  @override
  String agentInstallSkippedReason(Object reason) {
    return 'Skipped: $reason';
  }

  @override
  String agentInstallStoppedReason(Object reason) {
    return 'Stopped: $reason';
  }

  @override
  String agentInstallLlmFixed(Object fixed_command) {
    return 'LLM fix: $fixed_command';
  }

  @override
  String get agentInstallShowAll => 'Show all';

  @override
  String get agentInstallCollapse => 'Collapse';

  @override
  String get agentInstallOutputLabel => 'Output:';

  @override
  String get agentInstallLogLabel => 'Log:';

  @override
  String get nopasswdCheckboxLabel => 'Configure passwordless sudo (NOPASSWD)';

  @override
  String get nopasswdCheckboxSubtitle => 'Allows running commands via sudo without password prompt';

  @override
  String get nopasswdSetupSuccess => 'NOPASSWD sudo configured successfully';

  @override
  String get nopasswdSetupError => 'Failed to configure NOPASSWD: sudo password required';

  @override
  String get nopasswdSkippedRoot => 'NOPASSWD not needed: running as root';

  @override
  String get appUpdateCheckTitle => 'Check for updates';

  @override
  String get appUpdateCheckDesc => 'Check GitHub releases for a new SolAgent version';

  @override
  String get appUpdateChecking => 'Checking for updates…';

  @override
  String get appUpdateUpToDate => 'You have the latest version';

  @override
  String get appUpdateStoreManaged => 'Updates are managed by the app store';

  @override
  String appUpdateFailed(Object error) {
    return 'Failed to check for updates: $error';
  }

  @override
  String get appUpdateAvailableTitle => 'Update available';

  @override
  String appUpdateAvailableMessage(Object version, Object current) {
    return 'Version $version is available (installed: $current).';
  }

  @override
  String get appUpdateDownload => 'Update';

  @override
  String get appUpdateLater => 'Later';

  @override
  String get appUpdateSkip => 'Skip this version';

  @override
  String get toolRunCommand => 'Command on server';

  @override
  String get toolReadFile => 'Read file';

  @override
  String get toolWriteFile => 'Write file';

  @override
  String get toolSystemctlStatus => 'Service status';

  @override
  String get toolSystemctlRestart => 'Restart service';

  @override
  String get toolGetLogs => 'Service logs';

  @override
  String get toolCheckPorts => 'Check ports';

  @override
  String get toolValidateConfig => 'Check config';

  @override
  String get toolRetrieveKnowledge => 'Knowledge base (RAG)';

  @override
  String get toolRequestUserInput => 'Request parameter from user';

  @override
  String get sshAuthFailed => 'Wrong password. Check server settings.';

  @override
  String sshHostnameResolveFailed(String host) {
    return 'Could not resolve hostname: $host. Check internet connection.';
  }

  @override
  String sshConnectionError(String error) {
    return 'Connection error: $error';
  }

  @override
  String get sshKeyParseFailed => 'Could not parse SSH key';

  @override
  String get sshAuthFailedUser => 'Wrong SSH key or username. Check server settings.';

  @override
  String installerRagCommandsLoadFailed(String error) {
    return 'Could not get step commands from RAG: $error';
  }

  @override
  String get installerRagCommandsNotFound => 'No shell commands found in step documentation (```bash).';

  @override
  String installerStepCompletedSuccess(Object step, Object title) {
    return 'Step $step: $title — completed successfully.';
  }

  @override
  String installerStepCompletedLlmFixed(Object step, Object title) {
    return 'Step $step: $title — completed successfully (fixed by LLM).';
  }

  @override
  String installerUninstallCommandsLoadFailed(String error) {
    return 'Could not get uninstall commands for step from RAG: $error';
  }

  @override
  String get installerUninstallCommandsNotFound => 'No uninstall commands found in step documentation (quickstart/uninstall).';

  @override
  String installerUninstallRemoving(Object step, Object title) {
    return 'Step $step: $title — removing…';
  }

  @override
  String installerUninstallRemoved(Object step, Object title) {
    return 'Step $step: $title — removed.';
  }

  @override
  String installerUninstallError(Object step, Object output) {
    return 'Step $step: uninstall error — $output';
  }

  @override
  String installerVerifyGoalNotAchievable(Object step, Object title, Object describe) {
    return 'Step $step «$title»: goal check not achievable — $describe. Installation not started, LLM not called.';
  }

  @override
  String installerVerifyGoalFailed(Object step, Object title, Object describe) {
    return 'Step $step «$title»: commands executed, but goal check failed — $describe.';
  }

  @override
  String installerPrecheckPassed(Object step, Object title) {
    return 'Step $step: $title — goal check passed, step already completed.';
  }

  @override
  String installerPrecheckAlreadyInstalled(Object step, Object title) {
    return 'Step $step: $title — already installed, skipped.';
  }

  @override
  String installerPrecheckNotAchievable(Object step, Object title, Object describe) {
    return 'Step $step «$title»: check not achievable — $describe. Installation not started, LLM not called.';
  }

  @override
  String installerCommandCancelled(Object step) {
    return 'Step $step: command execution cancelled by user.';
  }

  @override
  String installerLlmFixLimitExceeded(Object output) {
    return 'LLM fix: limit of \$kMaxLlmFixAttempts fix attempts exceeded. Last error: $output. Fix manually or tap «Retry».';
  }

  @override
  String installerStepRagLoadFailed(String error) {
    return 'Could not get step commands from RAG: $error';
  }

  @override
  String get publicKeyDialogTitle => 'Public key';

  @override
  String get publicKeyDialogHint => 'Add this line to ~/.ssh/authorized_keys on the server (if there\'s no bootstrap password).';

  @override
  String get domainCannotBeDeleted => 'This domain cannot be deleted';

  @override
  String get select => 'Select';

  @override
  String get done => 'Done';

  @override
  String uninstallStepConfirmTitle(Object step) {
    return 'Delete step $step?';
  }

  @override
  String uninstallStepConfirmMessage(Object title) {
    return 'Uninstall commands will be executed for \"$title\". Step settings and data will be removed.';
  }

  @override
  String get resetInstallConfirmTitle => 'Reset installation?';

  @override
  String get resetInstallConfirmMessage => 'Current step state and entered parameters will be reset.';

  @override
  String get resetInstallButton => 'Reset';

  @override
  String get installerLoadingPlan => 'Loading installation plan from RAG…';

  @override
  String get installerLoadErrorFallback => 'Could not load installation plan';

  @override
  String get environmentCheckTitle => 'Environment check';

  @override
  String get installerRetryButton => 'Retry';

  @override
  String get installerParamDialogCancel => 'Cancel';

  @override
  String paramNotSet(String name) {
    return 'Parameter <\$name> not set';
  }

  @override
  String paramServerModeInvalid(String value) {
    return 'Parameter <server-mode> must be vps or nat; got: \$value';
  }

  @override
  String paramAddressInvalid(String name, String expected, String value) {
    return 'Parameter <\$name> must be: \$expected; got: \$value';
  }

  @override
  String get paramPublicIpHint => 'IPv4 or domain (e.g. sip.solplatform.pro)';

  @override
  String get paramPrivateIpHint => 'IPv4 address (e.g. 153.51.182.155)';

  @override
  String get modelsUnexpectedFormat => 'Unexpected response format from provider';

  @override
  String modelsAccessDenied(String endpoint) {
    return 'Access denied for \$endpoint. Check API key.';
  }

  @override
  String modelsEndpointNotFound(String endpoint) {
    return 'Models endpoint not found at \$endpoint';
  }

  @override
  String modelsTooManyRequests(String endpoint) {
    return 'Too many requests to \$endpoint. Try again later.';
  }

  @override
  String modelsConnectionFailed(String endpoint) {
    return 'Could not connect to \$endpoint. Check internet connection.';
  }

  @override
  String modelsRequestError(String endpoint, String error) {
    return 'Error requesting models from \$endpoint: \$error';
  }

  @override
  String terminalPasteResult(String text) {
    return 'Pasted: $text';
  }

  @override
  String serversGenericError(String error) {
    return 'Error: \$error';
  }

  @override
  String get serverPublicKeyMenuItem => 'Public key';

  @override
  String get bannerConnecting => 'Connecting to server…';

  @override
  String bannerConnectionError(String error) {
    return 'Connection error: $error';
  }

  @override
  String get bannerDisconnected => 'Not connected to server';

  @override
  String paramRequiredTitle(String field) {
    return 'Parameter required: $field';
  }

  @override
  String get orEnterAnswer => 'Or enter your answer:';

  @override
  String get customAnswerHint => 'Custom answer...';

  @override
  String get passwordHint => 'Password (no single quotes)';

  @override
  String get installerStepPending => 'Pending';

  @override
  String get installerStepRunning => 'Running...';

  @override
  String get installerParamDomainTitle => 'Server Domain';

  @override
  String get installerParamDomainPrompt => 'Identity domain for the server (e.g., sip.solplatform.pro) — a TLS certificate is issued for it and the exchange is configured.';

  @override
  String get installerParamServerModeTitle => 'Server Mode (VPS / NAT)';

  @override
  String get installerParamServerModePrompt => 'Select server mode: regular VPS with public IP (TURN external-ip=public IP) or server behind NAT (TURN external-ip=public IP/private IP).';

  @override
  String get installerParamPublicIpTitle => 'Public Address (IPv4 or domain)';

  @override
  String get installerParamPublicIpPrompt => 'Public server address: IPv4 or domain (e.g., sip.solplatform.pro). Domain is needed for SSL/TLS certificate.';

  @override
  String get installerParamPrivateIpTitle => 'Private IPv4 (NAT)';

  @override
  String get installerParamPrivateIpPrompt => 'Private IPv4 of the server in the local network/NAT (e.g., 10.130.0.10).';

  @override
  String get installerParamAppPasswordTitle => 'MySQL password for xmobile_sip';

  @override
  String get installerParamAppPasswordPrompt => 'Choose a password for the MySQL user xmobile_sip (Admin/application).';

  @override
  String get installerParamFlexisipPasswordTitle => 'MySQL password (Flexisip / xmobile-admin)';

  @override
  String get installerParamFlexisipPasswordPrompt => 'Choose a password for MySQL users (xmobile_sip and flexisip) — needed by Flexisip and DSN xmobile-admin.';

  @override
  String get installerParamAdminPasswordTitle => 'xmobile-admin administrator password';

  @override
  String get installerParamAdminPasswordPrompt => 'Choose a password for the xmobile-admin administrator (login: admin) — also used to log in to the SolSIP client.';

  @override
  String get installerParamAdminUrlTitle => 'xmobile-admin URL';

  @override
  String get installerParamAdminUrlPrompt => 'xmobile-admin URL (e.g., https://<domain>:8092).';

  @override
  String installerParamUnknownTitle(String name) {
    return 'Parameter $name';
  }

  @override
  String installerParamUnknownPrompt(String name) {
    return 'Value for parameter <$name>.';
  }

  @override
  String get installerParamVpsChoice => 'Regular VPS (public IP, no NAT)';

  @override
  String get installerParamNatChoice => 'Behind NAT (private IP; TURN external-ip=public/private)';

  @override
  String get installerParamEmptyValue => 'Value cannot be empty';

  @override
  String get installerParamPublicIpInvalid => 'Specify IPv4 or domain (e.g., sip.solplatform.pro)';

  @override
  String get installerParamPrivateIpInvalid => 'IPv4 address required, e.g. 153.51.182.155';

  @override
  String installerDialogTitle(String domainName) {
    return 'Install: $domainName';
  }

  @override
  String get installerDomainOnly => 'Install domain';

  @override
  String get installerResetTooltip => 'Reset installation';

  @override
  String installerEnvironmentUpdated(String stamp) {
    return 'updated $stamp';
  }

  @override
  String installerNoticesTitle(int count) {
    return 'Help & messages ($count)';
  }

  @override
  String installerCommandsLabel(int count) {
    return 'Commands ($count)';
  }

  @override
  String installerOutputLines(int count) {
    return '($count lines)';
  }

  @override
  String installerParamLabel(String name) {
    return 'Parameter <$name>';
  }
}
