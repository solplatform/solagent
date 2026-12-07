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
  String get bootstrapPasswordHint => 'Password for SSH authentication';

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
  String get bootstrapPasswordRequired => 'Enter the server password to continue';

  @override
  String get bootstrapRetryButton => 'Retry';

  @override
  String get bootstrapServerNoPasswordAuth => 'This server does not support password authentication. Use manual key installation instead.';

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
}
