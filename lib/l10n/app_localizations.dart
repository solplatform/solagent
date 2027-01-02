import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru')
  ];

  /// Application name
  ///
  /// In en, this message translates to:
  /// **'SolAgent'**
  String get app_name;

  /// Navigation title for Servers screen from main app
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get serversNavTitle;

  /// Settings screen title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Chat screen title
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chat;

  /// Send button label
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// API key field label
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get api_key;

  /// API key field hint
  ///
  /// In en, this message translates to:
  /// **'Enter your API key'**
  String get api_key_hint;

  /// Model field label
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get model;

  /// Model field hint
  ///
  /// In en, this message translates to:
  /// **'e.g. gpt-4o-mini, GigaChat'**
  String get model_hint;

  /// Provider field label
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get provider;

  /// GigaChat provider display name
  ///
  /// In en, this message translates to:
  /// **'GigaChat (Sber)'**
  String get provider_gigachat;

  /// OpenAI provider display name
  ///
  /// In en, this message translates to:
  /// **'OpenAI'**
  String get provider_openai;

  /// Grok provider display name
  ///
  /// In en, this message translates to:
  /// **'Grok (xAI)'**
  String get provider_grok;

  /// OpenRouter provider display name
  ///
  /// In en, this message translates to:
  /// **'OpenRouter'**
  String get provider_openrouter;

  /// Custom provider display name
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get provider_custom;

  /// Base URL field label
  ///
  /// In en, this message translates to:
  /// **'Base URL'**
  String get base_url;

  /// Base URL field hint
  ///
  /// In en, this message translates to:
  /// **'API endpoint'**
  String get base_url_hint;

  /// Domain field label
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get domain;

  /// Domain field hint
  ///
  /// In en, this message translates to:
  /// **'Knowledge base domain'**
  String get domain_hint;

  /// Theme setting label
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// System language option
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get locale_system;

  /// System theme option
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get theme_system;

  /// Light theme option
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get theme_light;

  /// Dark theme option
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get theme_dark;

  /// Language setting label
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// English language option
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// Russian language option
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get russian;

  /// Message input placeholder
  ///
  /// In en, this message translates to:
  /// **'Type a message...'**
  String get enter_message;

  /// Empty chat state text
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get no_messages;

  /// Chat start hint
  ///
  /// In en, this message translates to:
  /// **'Start a conversation'**
  String get start_conversation;

  /// Error label
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get error;

  /// Generic error message
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get unknown_error;

  /// Invalid API key message
  ///
  /// In en, this message translates to:
  /// **'Invalid API key'**
  String get invalid_api_key;

  /// Save button label
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Saved confirmation
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// Test connection button label
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get test_connection;

  /// Connection successful message
  ///
  /// In en, this message translates to:
  /// **'Connection OK'**
  String get connection_ok;

  /// Connection failed message
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get connection_failed;

  /// Go to chat button label
  ///
  /// In en, this message translates to:
  /// **'Go to Chat'**
  String get go_to_chat;

  /// Chat unavailable when API not configured
  ///
  /// In en, this message translates to:
  /// **'Configure API first'**
  String get chat_unavailable;

  /// Loading indicator for LLM response
  ///
  /// In en, this message translates to:
  /// **'Thinking...'**
  String get thinking;

  /// Clear chat button label
  ///
  /// In en, this message translates to:
  /// **'Clear chat'**
  String get clear_chat;

  /// Delete button label
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Cancel button label
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Confirm button label
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// Loading indicator
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// Retry button label
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// API configuration section title
  ///
  /// In en, this message translates to:
  /// **'API Configuration'**
  String get api_configuration;

  /// App preferences section title
  ///
  /// In en, this message translates to:
  /// **'App Preferences'**
  String get app_preferences;

  /// First-time setup hint
  ///
  /// In en, this message translates to:
  /// **'Configure your LLM provider to start chatting'**
  String get configure_first;

  /// API configured status
  ///
  /// In en, this message translates to:
  /// **'API Configured'**
  String get api_configured;

  /// API not configured status
  ///
  /// In en, this message translates to:
  /// **'API Not Configured'**
  String get api_not_configured;

  /// Ready to chat status
  ///
  /// In en, this message translates to:
  /// **'Ready to chat'**
  String get ready_to_chat;

  /// VPN warning message
  ///
  /// In en, this message translates to:
  /// **'Possible VPN disconnect. Some providers are unavailable from Russia.'**
  String get vpn_warning;

  /// Copy button label
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// Copied confirmation
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get copied_to_clipboard;

  /// Attach file button label
  ///
  /// In en, this message translates to:
  /// **'Attach file'**
  String get attach_file;

  /// Attached file label
  ///
  /// In en, this message translates to:
  /// **'Attached file'**
  String get attached_file;

  /// File read error message
  ///
  /// In en, this message translates to:
  /// **'Could not read file'**
  String get file_read_error;

  /// Unsupported file type message
  ///
  /// In en, this message translates to:
  /// **'File type not supported'**
  String get file_type_not_supported;

  /// Backend URL label
  ///
  /// In en, this message translates to:
  /// **'Backend URL'**
  String get backend_effective_url;

  /// Debug mode label
  ///
  /// In en, this message translates to:
  /// **'debug'**
  String get backend_mode_debug;

  /// Release mode label
  ///
  /// In en, this message translates to:
  /// **'release'**
  String get backend_mode_release;

  /// RAG toggle label
  ///
  /// In en, this message translates to:
  /// **'Use knowledge base (RAG)'**
  String get use_retrieval;

  /// RAG toggle hint
  ///
  /// In en, this message translates to:
  /// **'Fetch context from SolAgent backend before sending to LLM'**
  String get use_retrieval_hint;

  /// Servers screen title
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get serversTitle;

  /// Empty servers list message
  ///
  /// In en, this message translates to:
  /// **'No servers'**
  String get serversEmpty;

  /// Empty servers list hint
  ///
  /// In en, this message translates to:
  /// **'Add your first server by tapping +'**
  String get serversEmptyHint;

  /// Add server FAB label
  ///
  /// In en, this message translates to:
  /// **'Add server'**
  String get serversAddButton;

  /// Server label input hint
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get serversLabelField;

  /// Server host input hint
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get serversHostField;

  /// Server port input hint
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get serversPortField;

  /// Server username input hint
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get serversUsernameField;

  /// Label for pasted ssh connection command field
  ///
  /// In en, this message translates to:
  /// **'SSH command (paste)'**
  String get serversSshCommandField;

  /// Hint for ssh connection command field (example)
  ///
  /// In en, this message translates to:
  /// **'ssh -l user 1.2.3.4'**
  String get serversSshCommandHint;

  /// Tooltip for paste SSH command button
  ///
  /// In en, this message translates to:
  /// **'Paste from clipboard'**
  String get serversSshCommandPasteTooltip;

  /// SSH command parse error (generic syntax)
  ///
  /// In en, this message translates to:
  /// **'Could not parse SSH command'**
  String get serversSshCommandParseError;

  /// SSH command parse error: text does not contain ssh command
  ///
  /// In en, this message translates to:
  /// **'No ssh command found (example: ssh -l user 1.2.3.4)'**
  String get serversSshCommandNotSsh;

  /// SSH command parse error: host is missing
  ///
  /// In en, this message translates to:
  /// **'No host found in SSH command'**
  String get serversSshCommandNoHost;

  /// SSH command parse error: port is not valid
  ///
  /// In en, this message translates to:
  /// **'Invalid port in SSH command'**
  String get serversSshCommandBadPort;

  /// Warning about ignored ssh options
  ///
  /// In en, this message translates to:
  /// **'Unsupported options ignored: {options}'**
  String serversSshCommandIgnoredOptions(String options);

  /// Generate SSH key button label
  ///
  /// In en, this message translates to:
  /// **'Generate SSH key'**
  String get serversGenerateKeyButton;

  /// Copy public key button label
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get serversCopyPublicKeyButton;

  /// Public key copied confirmation
  ///
  /// In en, this message translates to:
  /// **'Public key copied'**
  String get serversCopySuccess;

  /// Instruction to add public key to authorized_keys
  ///
  /// In en, this message translates to:
  /// **'Add this key to ~/.ssh/authorized_keys on the server:'**
  String get serversAuthorizedKeysHint;

  /// Key generated dialog title
  ///
  /// In en, this message translates to:
  /// **'SSH key generated'**
  String get serversKeyGenerated;

  /// Public key label in dialog
  ///
  /// In en, this message translates to:
  /// **'Public key:'**
  String get serversPublicKeyLabel;

  /// Done button label
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get serversDone;

  /// Storage error dialog title
  ///
  /// In en, this message translates to:
  /// **'Storage error'**
  String get serversStorageError;

  /// Linux libsecret requirement hint
  ///
  /// In en, this message translates to:
  /// **'On Linux, libsecret (GNOME Keyring / KWallet) is required for secure storage.\nInstall: sudo apt install libsecret-1-dev'**
  String get serversStorageErrorHint;

  /// Key generation error message
  ///
  /// In en, this message translates to:
  /// **'Failed to generate key: {error}'**
  String serversGenerateError(String error);

  /// Terminal connecting status
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get terminalConnecting;

  /// Terminal connected status
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get terminalConnected;

  /// Terminal disconnected status
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get terminalDisconnected;

  /// Terminal error status
  ///
  /// In en, this message translates to:
  /// **'Terminal error'**
  String get terminalError;

  /// Terminal retry button label
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get terminalRetryButton;

  /// Terminal disconnect button
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get terminalDisconnectButton;

  /// Terminal output copied message
  ///
  /// In en, this message translates to:
  /// **'Output copied to clipboard'**
  String get terminalCopiedAll;

  /// Host key verification dialog title
  ///
  /// In en, this message translates to:
  /// **'Host key verification'**
  String get hostKeyDialogTitle;

  /// Host key fingerprint label in dialog
  ///
  /// In en, this message translates to:
  /// **'Fingerprint:'**
  String get hostKeyDialogFingerprintLabel;

  /// Trust host key button label
  ///
  /// In en, this message translates to:
  /// **'Trust'**
  String get hostKeyDialogTrustButton;

  /// Cancel host key dialog button label
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get hostKeyDialogCancelButton;

  /// Host key not trusted error
  ///
  /// In en, this message translates to:
  /// **'Host key not trusted'**
  String get errorHostKeyNotTrusted;

  /// Host key mismatch error
  ///
  /// In en, this message translates to:
  /// **'Host key mismatch'**
  String get errorHostKeyMismatch;

  /// Connection failed error
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get errorConnectionFailed;

  /// Authentication failed error
  ///
  /// In en, this message translates to:
  /// **'Authentication failed'**
  String get errorAuthFailed;

  /// SSH key not found error
  ///
  /// In en, this message translates to:
  /// **'SSH key not found'**
  String get errorKeyNotFound;

  /// External error (message shown as-is)
  ///
  /// In en, this message translates to:
  /// **'{message}'**
  String errorExternal(String message);

  /// Delete server confirmation dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete server'**
  String get serversDeleteConfirmTitle;

  /// Delete confirmation button label
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get serversDeleteConfirmButton;

  /// Delete cancellation button label
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get serversDeleteCancelButton;

  /// Terminal button tooltip
  ///
  /// In en, this message translates to:
  /// **'Open terminal'**
  String get serverTerminalTooltip;

  /// Server profiles load error
  ///
  /// In en, this message translates to:
  /// **'Failed to load server profiles: {error}'**
  String serversLoadError(String error);

  /// Host key verification dialog message
  ///
  /// In en, this message translates to:
  /// **'This host key is not previously trusted. Do you want to trust it and connect?'**
  String get hostKeyDialogMessage;

  /// Host key changed dialog message
  ///
  /// In en, this message translates to:
  /// **'The host key has changed. This may indicate the server was reinstalled. Trust the new key?'**
  String get hostKeyDialogChangedMessage;

  /// Delete server confirmation message with label placeholder
  ///
  /// In en, this message translates to:
  /// **'Delete \"{label}\"? This will not remove the SSH key from secure storage.'**
  String deleteConfirmMessage(String label);

  /// Button to show public key in add server dialog
  ///
  /// In en, this message translates to:
  /// **'Show public key'**
  String get toggleKeyVisible;

  /// Button to hide public key in add server dialog
  ///
  /// In en, this message translates to:
  /// **'Hide key'**
  String get toggleKeyHidden;

  /// Password field label for bootstrap
  ///
  /// In en, this message translates to:
  /// **'Server password'**
  String get bootstrapPasswordLabel;

  /// Password field hint for bootstrap
  ///
  /// In en, this message translates to:
  /// **'Password for SSH authentication (leave empty to use local SSH key ~/.ssh/id_*)'**
  String get bootstrapPasswordHint;

  /// Checkbox label for bootstrap key installation
  ///
  /// In en, this message translates to:
  /// **'Generate key and install on server'**
  String get bootstrapInstallKeyCheckbox;

  /// Status message during key installation
  ///
  /// In en, this message translates to:
  /// **'Installing key on server...'**
  String get bootstrapInstalling;

  /// Status message during key verification
  ///
  /// In en, this message translates to:
  /// **'Verifying key login...'**
  String get bootstrapVerifying;

  /// Success message after bootstrap
  ///
  /// In en, this message translates to:
  /// **'Key installed successfully'**
  String get bootstrapSuccess;

  /// Title for bootstrap failure dialog
  ///
  /// In en, this message translates to:
  /// **'Key installation failed'**
  String get bootstrapFailedTitle;

  /// Generic auth failed message for bootstrap
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Check the password and try again.'**
  String get bootstrapAuthFailedMessage;

  /// Key verification failed message for bootstrap
  ///
  /// In en, this message translates to:
  /// **'Key login verification failed. The key may not have been installed correctly.'**
  String get bootstrapVerifyFailedMessage;

  /// Error when password is empty for bootstrap
  ///
  /// In en, this message translates to:
  /// **'Enter the server password or add a local SSH key (~/.ssh/id_*)'**
  String get bootstrapPasswordRequired;

  /// Bootstrap password-required title on Android/iOS (no local ~/.ssh keys)
  ///
  /// In en, this message translates to:
  /// **'Enter the server password or add the app public key manually'**
  String get bootstrapPasswordRequiredMobile;

  /// Hint under the bootstrap error dialog on Android/iOS
  ///
  /// In en, this message translates to:
  /// **'A phone has no local SSH keys (~/.ssh). If the user has no password, add the app public key on the server manually: server menu → \"Public key\" → copy it into ~/.ssh/authorized_keys.'**
  String get bootstrapPasswordRequiredHintMobile;

  /// Password field hint for bootstrap on Android/iOS
  ///
  /// In en, this message translates to:
  /// **'Server user password (on a phone the key cannot be installed without a password — add the public key manually)'**
  String get bootstrapPasswordHintMobile;

  /// Retry button for bootstrap failure
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get bootstrapRetryButton;

  /// Message when server has PasswordAuthentication no
  ///
  /// In en, this message translates to:
  /// **'This server does not support password authentication. Use manual key installation instead.'**
  String get bootstrapServerNoPasswordAuth;

  /// Tooltip for the (i) bootstrap help icon
  ///
  /// In en, this message translates to:
  /// **'Why key installation fails'**
  String get bootstrapHelpTooltip;

  /// Title of the bootstrap help dialog
  ///
  /// In en, this message translates to:
  /// **'Key installation: why it fails'**
  String get bootstrapHelpTitle;

  /// Close button of the bootstrap help dialog
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get bootstrapHelpClose;

  /// Short hint on bootstrap auth failure
  ///
  /// In en, this message translates to:
  /// **'Common cause: the user password is locked after a server reinstall. Tap ⓘ for details.'**
  String get bootstrapAuthFailedHint;

  /// Help text: bootstrap failure causes and fixes
  ///
  /// In en, this message translates to:
  /// **'A password is needed only for the first login to append the app key to ~/.ssh/authorized_keys.\n\nMost common cause of password failure (SSHAuthFailError / All authentication methods failed):\n• The user password is locked after server/VM reinstall — on the server passwd -S <user> shows status L. Unlock: sudo passwd -u <user> (the password stays the same).\n• No password is set: sudo passwd <user>.\n• Wrong username: check the actual user (on the server: getent passwd <user>).\n• Password/PAM login is disabled: the server needs KbdInteractiveAuthentication yes or PasswordAuthentication yes (drop-in /etc/ssh/sshd_config.d/99-solagent.conf), then sudo sshd -t && sudo systemctl restart ssh.\n\nOpenSSH 10.2 usually does not offer the password method — the app automatically uses keyboard-interactive (PAM). This is normal.\n\nIf there is no password but you log in by SSH key from a desktop (Linux/macOS/Windows): leave the password field empty — the app will try local keys ~/.ssh/id_*.\n\nAndroid/iOS: there is no local ~/.ssh. If there is no password — set one (sudo passwd <user>) or add the app public key to ~/.ssh/authorized_keys (profile menu → Public key).\n\nCheck from a computer:\nssh -o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive <user>@<host> true'**
  String get bootstrapHelpBody;

  /// Menu item to reinstall SSH key on server
  ///
  /// In en, this message translates to:
  /// **'Reinstall key'**
  String get reinstallKeyMenuItem;

  /// Title for HITL confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Confirm Dangerous Action'**
  String get hitlConfirmTitle;

  /// Approve button in HITL dialog
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get hitlApprove;

  /// Reject button in HITL dialog
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get hitlReject;

  /// Tools debug screen title
  ///
  /// In en, this message translates to:
  /// **'Tools Debug'**
  String get toolsDebugTitle;

  /// Execute button label for tools
  ///
  /// In en, this message translates to:
  /// **'Execute'**
  String get toolsExecuteButton;

  /// Arguments input label for tools
  ///
  /// In en, this message translates to:
  /// **'Arguments'**
  String get toolsArgumentLabel;

  /// Result label for tool execution
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get toolsResultLabel;

  /// Exit code label for tool result
  ///
  /// In en, this message translates to:
  /// **'Exit Code'**
  String get toolsExitCodeLabel;

  /// Duration label for tool result
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get toolsDurationLabel;

  /// Title for HITL confirmation dialog in tools
  ///
  /// In en, this message translates to:
  /// **'Confirm Dangerous Action'**
  String get hitlDialogTitle;

  /// Command label in HITL dialog
  ///
  /// In en, this message translates to:
  /// **'Command:'**
  String get hitlDialogCommandLabel;

  /// Execute button in HITL dialog
  ///
  /// In en, this message translates to:
  /// **'Execute'**
  String get hitlDialogExecuteButton;

  /// Cancel button in HITL dialog
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get hitlDialogCancelButton;

  /// Tooltip for opening tools debug screen
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get toolsOpenButton;

  /// Label shown while a tool is executing
  ///
  /// In en, this message translates to:
  /// **'Running...'**
  String get toolsRunning;

  /// Help screen title
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get helpTitle;

  /// Project website link title in help screen
  ///
  /// In en, this message translates to:
  /// **'Project website & support'**
  String get helpWebsiteTitle;

  /// Project website link description
  ///
  /// In en, this message translates to:
  /// **'Official SolPlatform website: apps, news and project support.'**
  String get helpWebsiteDesc;

  /// Close button label on help screen
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get helpCloseButton;

  /// Section title for work modes
  ///
  /// In en, this message translates to:
  /// **'Two Work Modes'**
  String get helpModesTitle;

  /// LLM chat mode title
  ///
  /// In en, this message translates to:
  /// **'Chat with LLM'**
  String get helpModesLlmTitle;

  /// LLM chat mode description
  ///
  /// In en, this message translates to:
  /// **'Main screen for questions like \"what is\", \"how to configure\", and checking LLM and RAG. Works without a server or SSH.'**
  String get helpModesLlmDesc;

  /// Servers mode title
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get helpModesServersTitle;

  /// Servers mode description
  ///
  /// In en, this message translates to:
  /// **'Connect to a server, use the terminal, and run tools via chat with the agent. Requires SSH and supports HITL.'**
  String get helpModesServersDesc;

  /// Section title for adding a server
  ///
  /// In en, this message translates to:
  /// **'How to Add a Server'**
  String get helpAddServerTitle;

  /// Description of adding a server
  ///
  /// In en, this message translates to:
  /// **'Go to \"Servers\" → \"Add server\". Enter host/port/user + SSH key (or bootstrap with password). Save, then use the terminal icon or chat icon for the agent on this server.'**
  String get helpAddServerDesc;

  /// Section title for RAG explanation
  ///
  /// In en, this message translates to:
  /// **'What is RAG'**
  String get helpRagTitle;

  /// RAG explanation
  ///
  /// In en, this message translates to:
  /// **'A knowledge base for your domain ({domain}). Answers \"how\", \"why\", and \"what is\" questions. Works in both regular chat and agent chat.'**
  String helpRagDesc(String domain);

  /// Section title for tools and HITL
  ///
  /// In en, this message translates to:
  /// **'What are Tools and HITL'**
  String get helpToolsTitle;

  /// Tools and HITL explanation
  ///
  /// In en, this message translates to:
  /// **'The agent can run commands on the server: read files, check service status, view logs. Dangerous actions (overwriting files, restarting services) require your confirmation (HITL).'**
  String get helpToolsDesc;

  /// Section title for troubleshooting
  ///
  /// In en, this message translates to:
  /// **'Troubleshooting'**
  String get helpTroubleshootingTitle;

  /// LLM troubleshooting hint
  ///
  /// In en, this message translates to:
  /// **'LLM not working? Check your API settings in Settings.'**
  String get helpTroubleshootingLlm;

  /// RAG troubleshooting hint
  ///
  /// In en, this message translates to:
  /// **'RAG empty? Try asking \"what is Flexisip\". If no result, the domain is not indexed yet.'**
  String get helpTroubleshootingRag;

  /// No description provided for @helpTroubleshootingSsh.
  ///
  /// In en, this message translates to:
  /// **'SSH not connecting? Check the terminal. If it fails, verify the SSH key and host.'**
  String get helpTroubleshootingSsh;

  /// Chat screen title with server label
  ///
  /// In en, this message translates to:
  /// **'Agent Chat — {label}'**
  String agentChatTitle(String label);

  /// Tooltip for chat icon in servers list
  ///
  /// In en, this message translates to:
  /// **'Chat with agent'**
  String get agentChatTooltip;

  /// Input field placeholder
  ///
  /// In en, this message translates to:
  /// **'Ask the agent...'**
  String get agentChatInputHint;

  /// Send button label
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get agentChatSendButton;

  /// Disconnect button label
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get agentChatDisconnectButton;

  /// Connecting status
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get agentChatConnecting;

  /// Connected status
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get agentChatConnected;

  /// Disconnected status
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get agentChatDisconnected;

  /// Error status
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get agentChatError;

  /// Tool call message
  ///
  /// In en, this message translates to:
  /// **'Calling {toolName}…'**
  String agentToolCallMessage(String toolName);

  /// Tool result message
  ///
  /// In en, this message translates to:
  /// **'{toolName} result:\n{result}'**
  String agentToolResultMessage(String toolName, String result);

  /// HITL dialog title
  ///
  /// In en, this message translates to:
  /// **'Confirm Dangerous Action'**
  String get agentHitlTitle;

  /// HITL command label
  ///
  /// In en, this message translates to:
  /// **'Command:'**
  String get agentHitlCommandLabel;

  /// HITL step label for installer mode
  ///
  /// In en, this message translates to:
  /// **'Step:'**
  String get agentHitlStepLabel;

  /// HITL execute button
  ///
  /// In en, this message translates to:
  /// **'Execute'**
  String get agentHitlExecuteButton;

  /// HITL cancel button
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get agentHitlCancelButton;

  /// Cancelled message
  ///
  /// In en, this message translates to:
  /// **'User cancelled'**
  String get agentHitlCancelledMessage;

  /// Final answer label
  ///
  /// In en, this message translates to:
  /// **'Answer:'**
  String get agentFinalAnswerLabel;

  /// Error prefix
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get agentErrorPrefix;

  /// Toggle to show collapsed tool result details
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get showDetails;

  /// Toggle to hide collapsed tool result details
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get hideDetails;

  /// log_action tool: action field label
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get logActionActionLabel;

  /// log_action tool: command field label
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get logActionCommandLabel;

  /// log_action tool: summary field label
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get logActionSummaryLabel;

  /// log_action tool description for LLM function-calling
  ///
  /// In en, this message translates to:
  /// **'Log an action to the server\'s action journal (~/.solagent/actions.log). Use for recording important actions: package installations, configuration changes, service restarts.'**
  String get logActionDescription;

  /// read_actions_log tool: n parameter label
  ///
  /// In en, this message translates to:
  /// **'Number of entries'**
  String get readActionsLogNLabel;

  /// read_actions_log tool description for LLM function-calling
  ///
  /// In en, this message translates to:
  /// **'Read the last N entries from the server\'s action journal (~/.solagent/actions.log). Use at the start of a session to understand context of previous actions.'**
  String get readActionsLogDescription;

  /// Clear only the visible chat bubbles
  ///
  /// In en, this message translates to:
  /// **'Clear screen'**
  String get clearScreen;

  /// Clear all messages and delete stored history
  ///
  /// In en, this message translates to:
  /// **'Clear chat history'**
  String get clearHistory;

  /// Confirmation dialog title for clearing history
  ///
  /// In en, this message translates to:
  /// **'Clear chat history?'**
  String get clearHistoryConfirmTitle;

  /// Confirmation dialog message with label placeholder
  ///
  /// In en, this message translates to:
  /// **'Delete chat history for {label}? This cannot be undone.'**
  String clearHistoryConfirmMessage(String label);

  /// Clear the actions.log file on the remote server
  ///
  /// In en, this message translates to:
  /// **'Clear server log'**
  String get clearServerLog;

  /// Confirmation dialog title for clearing server log
  ///
  /// In en, this message translates to:
  /// **'Clear server action log?'**
  String get clearServerLogConfirmTitle;

  /// Confirmation dialog message with host placeholder
  ///
  /// In en, this message translates to:
  /// **'Delete the action journal on server {host}? The agent will lose context from previous sessions. This cannot be undone.'**
  String clearServerLogConfirmMessage(String host);

  /// Confirmation button label
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearConfirm;

  /// Cancel button label
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get clearCancel;

  /// Tooltip for the clear popup menu icon
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearScreenTooltip;

  /// Success snackbar after clearing server log
  ///
  /// In en, this message translates to:
  /// **'Server log cleared'**
  String get clearServerLogSuccess;

  /// Error snackbar after failing to clear server log
  ///
  /// In en, this message translates to:
  /// **'Failed to clear server log: {error}'**
  String clearServerLogError(String error);

  /// Message about an expired file from chat history
  ///
  /// In en, this message translates to:
  /// **'File from history is no longer available (provider: {providerName}). Please attach the file again.'**
  String attachmentExpiredMessage(String providerName);

  /// Settings tab: General
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsTabGeneral;

  /// Settings tab: Domains
  ///
  /// In en, this message translates to:
  /// **'Domains'**
  String get settingsTabDomains;

  /// Settings tab: LLM Profiles
  ///
  /// In en, this message translates to:
  /// **'LLM Profiles'**
  String get settingsTabLlmProfiles;

  /// Add domain FAB label
  ///
  /// In en, this message translates to:
  /// **'Add domain'**
  String get domainsAddButton;

  /// Edit domain dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit domain'**
  String get domainsEditTitle;

  /// Add domain dialog title
  ///
  /// In en, this message translates to:
  /// **'Add domain'**
  String get domainsAddTitle;

  /// Delete domain confirmation
  ///
  /// In en, this message translates to:
  /// **'Delete domain \"{name}\"?'**
  String domainsDeleteConfirm(String name);

  /// Edit menu item for domain
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get domainsEdit;

  /// Delete menu item for domain
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get domainsDelete;

  /// Domain display name field label
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get domainsNameLabel;

  /// Domain display name hint
  ///
  /// In en, this message translates to:
  /// **'e.g. Flexisip'**
  String get domainsNameHint;

  /// Domain value field label
  ///
  /// In en, this message translates to:
  /// **'Value (for /api/chat)'**
  String get domainsValueLabel;

  /// Domain value hint
  ///
  /// In en, this message translates to:
  /// **'e.g. flexisip'**
  String get domainsValueHint;

  /// Domain LLM profile binding dropdown label
  ///
  /// In en, this message translates to:
  /// **'LLM Profile'**
  String get domainsLlmProfileLabel;

  /// No LLM profile selected
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get domainsLlmProfileNone;

  /// Set domain as active
  ///
  /// In en, this message translates to:
  /// **'Set as active'**
  String get domainsSetActive;

  /// Active domain indicator
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get domainsActiveLabel;

  /// Empty domains list message
  ///
  /// In en, this message translates to:
  /// **'No domains yet'**
  String get domainsNoDomains;

  /// Empty domains list hint
  ///
  /// In en, this message translates to:
  /// **'Add a domain to start using RAG'**
  String get domainsNoDomainsHint;

  /// SnackBar after saving a domain
  ///
  /// In en, this message translates to:
  /// **'Domain saved'**
  String get domainSaved;

  /// Add LLM profile FAB label
  ///
  /// In en, this message translates to:
  /// **'Add profile'**
  String get llmProfilesAddButton;

  /// Edit LLM profile dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get llmProfilesEditTitle;

  /// Add LLM profile dialog title
  ///
  /// In en, this message translates to:
  /// **'Add profile'**
  String get llmProfilesAddTitle;

  /// Delete LLM profile confirmation
  ///
  /// In en, this message translates to:
  /// **'Delete profile \"{name}\"?'**
  String llmProfilesDeleteConfirm(String name);

  /// Edit menu item for LLM profile
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get llmProfilesEdit;

  /// Delete menu item for LLM profile
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get llmProfilesDelete;

  /// Warning that profile is in use by domains
  ///
  /// In en, this message translates to:
  /// **'This profile is used by: {domains}. Deleting will not remove the profile from domains.'**
  String llmProfilesDeleteInUse(String domains);

  /// SnackBar after saving an LLM profile
  ///
  /// In en, this message translates to:
  /// **'Profile saved'**
  String get profileSaved;

  /// LLM profile name field label
  ///
  /// In en, this message translates to:
  /// **'Profile name'**
  String get llmProfileNameLabel;

  /// LLM profile name hint
  ///
  /// In en, this message translates to:
  /// **'e.g. GigaChat-3-Ultra'**
  String get llmProfileNameHint;

  /// Validation error for empty profile name
  ///
  /// In en, this message translates to:
  /// **'Profile name is required'**
  String get llmProfileNameRequired;

  /// Validation error for empty model
  ///
  /// In en, this message translates to:
  /// **'Model is required'**
  String get llmProfileModelRequired;

  /// Validation error for empty Client ID
  ///
  /// In en, this message translates to:
  /// **'Client ID is required'**
  String get llmProfileClientIdRequired;

  /// Validation error for empty Client Secret
  ///
  /// In en, this message translates to:
  /// **'Client Secret is required'**
  String get llmProfileClientSecretRequired;

  /// Validation error for empty API key
  ///
  /// In en, this message translates to:
  /// **'API key is required'**
  String get llmProfileApiKeyRequired;

  /// LLM profile provider dropdown label
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get llmProfileProviderLabel;

  /// LLM profile model field label
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get llmProfileModelLabel;

  /// LLM profile API key field label
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get llmProfileApiKeyLabel;

  /// LLM profile API key hint
  ///
  /// In en, this message translates to:
  /// **'sk-... or clientId:clientSecret for GigaChat'**
  String get llmProfileApiKeyHint;

  /// GigaChat Client ID field label
  ///
  /// In en, this message translates to:
  /// **'Client ID'**
  String get llmProfileGigaChatClientIdLabel;

  /// Client Secret field label for GigaChat
  ///
  /// In en, this message translates to:
  /// **'Client Secret'**
  String get llmProfileGigaChatClientSecretLabel;

  /// Warning about GigaChat model selection for installer
  ///
  /// In en, this message translates to:
  /// **'⚠️ For server installation (installer) use GigaChat-3-Pro or GigaChat-3-Ultra. Lightning models work unreliably with tools (tools) — may introduce typos in commands.'**
  String get llmProfileGigaChatModelWarning;

  /// LLM profile base URL field label
  ///
  /// In en, this message translates to:
  /// **'Base URL'**
  String get llmProfileBaseUrlLabel;

  /// LLM profile retrieval toggle label
  ///
  /// In en, this message translates to:
  /// **'Use retrieval (RAG)'**
  String get llmProfileUseRetrievalLabel;

  /// Empty LLM profiles list message
  ///
  /// In en, this message translates to:
  /// **'No profiles yet'**
  String get llmProfilesNoProfiles;

  /// Empty LLM profiles list hint
  ///
  /// In en, this message translates to:
  /// **'Add an LLM profile to connect to a provider'**
  String get llmProfilesNoProfilesHint;

  /// Error when no active domain is set
  ///
  /// In en, this message translates to:
  /// **'No active domain selected'**
  String get setupRequiredDomain;

  /// Error when domain has no LLM profile
  ///
  /// In en, this message translates to:
  /// **'No LLM profile linked to domain'**
  String get setupRequiredProfile;

  /// Error when no API key is set
  ///
  /// In en, this message translates to:
  /// **'API key not configured — enter a key in LLM profile settings'**
  String get setupRequiredNoKey;

  /// General setup required error for chat
  ///
  /// In en, this message translates to:
  /// **'Configure a domain and LLM profile in Settings before sending messages.'**
  String get setupRequiredMessage;

  /// No description provided for @setupRequiredGoToSettings.
  ///
  /// In en, this message translates to:
  /// **'Go to Settings'**
  String get setupRequiredGoToSettings;

  /// Tooltip for the refresh models button
  ///
  /// In en, this message translates to:
  /// **'Refresh models'**
  String get refreshModelsTooltip;

  /// Loading indicator for model refresh
  ///
  /// In en, this message translates to:
  /// **'Loading models...'**
  String get refreshModelsLoading;

  /// Error message when model refresh fails
  ///
  /// In en, this message translates to:
  /// **'Error loading models: {error}'**
  String refreshModelsError(String error);

  /// Message when API key is empty
  ///
  /// In en, this message translates to:
  /// **'Enter an API key to load the models list'**
  String get refreshModelsNoKey;

  /// No description provided for @refreshModelsUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Models list is unavailable for this provider, enter the model manually'**
  String get refreshModelsUnsupported;

  /// Label for the active domain indicator in chat AppBar
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get activeDomainLabel;

  /// Text shown when no domain is selected
  ///
  /// In en, this message translates to:
  /// **'Select domain'**
  String get selectDomain;

  /// Title for the domain selection bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Select a domain'**
  String get selectDomainTitle;

  /// Message shown when there are no domains
  ///
  /// In en, this message translates to:
  /// **'No domains configured. Create one in Settings.'**
  String get noDomainsConfigured;

  /// Name of the system domain without RAG
  ///
  /// In en, this message translates to:
  /// **'No RAG'**
  String get noRagDomainName;

  /// Label for the useRetrieval toggle in LLM profile dialog
  ///
  /// In en, this message translates to:
  /// **'Use knowledge base (RAG)'**
  String get useRetrievalLabel;

  /// Subtitle explaining the useRetrieval toggle behavior
  ///
  /// In en, this message translates to:
  /// **'Regular chat: injects KB context. Agent chat: LLM can call retrieve_knowledge. Disabled — no RAG anywhere, retrieve_knowledge unavailable in agent chat.'**
  String get useRetrievalSubtitle;

  /// Tooltip for the install button in agent chat AppBar
  ///
  /// In en, this message translates to:
  /// **'Install domain'**
  String get agentInstallTooltip;

  /// Message shown when installer starts
  ///
  /// In en, this message translates to:
  /// **'Starting installation of {domainName}...'**
  String agentInstallStarting(Object domainName);

  /// Message shown when steps are extracted from RAG
  ///
  /// In en, this message translates to:
  /// **'{count} installation steps extracted for {domainName}. Review and execute each step.'**
  String agentInstallStepsFound(Object count, Object domainName);

  /// Title of installer panel
  ///
  /// In en, this message translates to:
  /// **'Installation Steps'**
  String get agentInstallTitle;

  /// Button to exit installer mode
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get agentInstallExit;

  /// Button to execute a single step
  ///
  /// In en, this message translates to:
  /// **'Execute'**
  String get agentInstallExecuteStep;

  /// Button to retry a failed step
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get agentInstallRetry;

  /// Button to reinstall or update a completed step
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get agentInstallUpdate;

  /// Button to remove components installed by a step
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get agentInstallDelete;

  /// Button to skip a failed step
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get agentInstallSkip;

  /// Message shown when a step is completed
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — completed successfully.'**
  String agentInstallStepCompleted(Object step, Object title);

  /// Message shown when a step is skipped because it's already installed
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — already installed, skipped.'**
  String agentInstallStepSkippedAlreadyInstalled(Object step, Object title);

  /// Banner shown when there's a pending installation to resume
  ///
  /// In en, this message translates to:
  /// **'Installation incomplete: {pendingCount} step(s) remaining. Resume?'**
  String agentInstallResumeBanner(Object pendingCount);

  /// Button to resume installation
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get agentInstallResume;

  /// Button to clear persisted installer state
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get agentInstallClear;

  /// Status label for completed step
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get agentInstallStatusCompleted;

  /// Status label for failed step
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get agentInstallStatusFailed;

  /// Status label for skipped step
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get agentInstallStatusSkipped;

  /// Status label for LLM fixing in progress
  ///
  /// In en, this message translates to:
  /// **'LLM fixing…'**
  String get agentInstallStatusFixing;

  /// Status label for step fixed by LLM retry
  ///
  /// In en, this message translates to:
  /// **'Fixed by LLM'**
  String get agentInstallStatusRetried;

  /// Label for retried command after LLM fix
  ///
  /// In en, this message translates to:
  /// **'Retry: {command}'**
  String agentInstallRetryCommand(Object command);

  /// Label for skipped step with reason
  ///
  /// In en, this message translates to:
  /// **'Skipped: {reason}'**
  String agentInstallSkippedReason(Object reason);

  /// Label for step stopped by LLM
  ///
  /// In en, this message translates to:
  /// **'Stopped: {reason}'**
  String agentInstallStoppedReason(Object reason);

  /// Log entry for LLM fix suggestion
  ///
  /// In en, this message translates to:
  /// **'LLM fix: {fixed_command}'**
  String agentInstallLlmFixed(Object fixed_command);

  /// Button to expand full command output
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get agentInstallShowAll;

  /// Button to collapse command output
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get agentInstallCollapse;

  /// Label for command output section
  ///
  /// In en, this message translates to:
  /// **'Output:'**
  String get agentInstallOutputLabel;

  /// Label for command log section
  ///
  /// In en, this message translates to:
  /// **'Log:'**
  String get agentInstallLogLabel;

  /// Checkbox label for configuring NOPASSWD sudo
  ///
  /// In en, this message translates to:
  /// **'Configure passwordless sudo (NOPASSWD)'**
  String get nopasswdCheckboxLabel;

  /// Subtitle explaining NOPASSWD checkbox
  ///
  /// In en, this message translates to:
  /// **'Allows running commands via sudo without password prompt'**
  String get nopasswdCheckboxSubtitle;

  /// Success message after NOPASSWD configuration
  ///
  /// In en, this message translates to:
  /// **'NOPASSWD sudo configured successfully'**
  String get nopasswdSetupSuccess;

  /// Error message for NOPASSWD configuration failure
  ///
  /// In en, this message translates to:
  /// **'Failed to configure NOPASSWD: sudo password required'**
  String get nopasswdSetupError;

  /// Message indicating NOPASSWD skipped for root
  ///
  /// In en, this message translates to:
  /// **'NOPASSWD not needed: running as root'**
  String get nopasswdSkippedRoot;

  /// Title of manual update check tile in Help
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get appUpdateCheckTitle;

  /// Subtitle of manual update check tile
  ///
  /// In en, this message translates to:
  /// **'Check GitHub releases for a new SolAgent version'**
  String get appUpdateCheckDesc;

  /// Shown while update check is running
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get appUpdateChecking;

  /// Message when no update is available
  ///
  /// In en, this message translates to:
  /// **'You have the latest version'**
  String get appUpdateUpToDate;

  /// Message when installed from Google Play or RuStore
  ///
  /// In en, this message translates to:
  /// **'Updates are managed by the app store'**
  String get appUpdateStoreManaged;

  /// Message when update check failed
  ///
  /// In en, this message translates to:
  /// **'Failed to check for updates: {error}'**
  String appUpdateFailed(Object error);

  /// Title of update available dialog
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get appUpdateAvailableTitle;

  /// Message of update available dialog
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available (installed: {current}).'**
  String appUpdateAvailableMessage(Object version, Object current);

  /// Button to open the latest release download page
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get appUpdateDownload;

  /// Button to remind later
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get appUpdateLater;

  /// Button to skip this version
  ///
  /// In en, this message translates to:
  /// **'Skip this version'**
  String get appUpdateSkip;

  /// Display name for run_command tool
  ///
  /// In en, this message translates to:
  /// **'Command on server'**
  String get toolRunCommand;

  /// Display name for read_file tool
  ///
  /// In en, this message translates to:
  /// **'Read file'**
  String get toolReadFile;

  /// Display name for write_file tool
  ///
  /// In en, this message translates to:
  /// **'Write file'**
  String get toolWriteFile;

  /// Display name for systemctl_status tool
  ///
  /// In en, this message translates to:
  /// **'Service status'**
  String get toolSystemctlStatus;

  /// Display name for systemctl_restart tool
  ///
  /// In en, this message translates to:
  /// **'Restart service'**
  String get toolSystemctlRestart;

  /// Display name for get_logs tool
  ///
  /// In en, this message translates to:
  /// **'Service logs'**
  String get toolGetLogs;

  /// Display name for check_ports tool
  ///
  /// In en, this message translates to:
  /// **'Check ports'**
  String get toolCheckPorts;

  /// Display name for validate_config tool
  ///
  /// In en, this message translates to:
  /// **'Check config'**
  String get toolValidateConfig;

  /// Display name for retrieve_knowledge tool
  ///
  /// In en, this message translates to:
  /// **'Knowledge base (RAG)'**
  String get toolRetrieveKnowledge;

  /// Display name for request_user_input tool
  ///
  /// In en, this message translates to:
  /// **'Request parameter from user'**
  String get toolRequestUserInput;

  /// SSH password authentication failed
  ///
  /// In en, this message translates to:
  /// **'Wrong password. Check server settings.'**
  String get sshAuthFailed;

  /// SSH hostname resolution failed
  ///
  /// In en, this message translates to:
  /// **'Could not resolve hostname: {host}. Check internet connection.'**
  String sshHostnameResolveFailed(String host);

  /// Generic SSH connection error
  ///
  /// In en, this message translates to:
  /// **'Connection error: {error}'**
  String sshConnectionError(String error);

  /// SSH private key parsing failed
  ///
  /// In en, this message translates to:
  /// **'Could not parse SSH key'**
  String get sshKeyParseFailed;

  /// SSH key/user authentication failed
  ///
  /// In en, this message translates to:
  /// **'Wrong SSH key or username. Check server settings.'**
  String get sshAuthFailedUser;

  /// RAG command loading error
  ///
  /// In en, this message translates to:
  /// **'Could not get step commands from RAG: {error}'**
  String installerRagCommandsLoadFailed(String error);

  /// No bash commands in step docs
  ///
  /// In en, this message translates to:
  /// **'No shell commands found in step documentation (```bash).'**
  String get installerRagCommandsNotFound;

  /// Step completed notice
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — completed successfully.'**
  String installerStepCompletedSuccess(Object step, Object title);

  /// Step completed after LLM fix notice
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — completed successfully (fixed by LLM).'**
  String installerStepCompletedLlmFixed(Object step, Object title);

  /// Uninstall command loading error
  ///
  /// In en, this message translates to:
  /// **'Could not get uninstall commands for step from RAG: {error}'**
  String installerUninstallCommandsLoadFailed(String error);

  /// No uninstall commands in step docs
  ///
  /// In en, this message translates to:
  /// **'No uninstall commands found in step documentation (quickstart/uninstall).'**
  String get installerUninstallCommandsNotFound;

  /// Uninstall in progress notice
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — removing…'**
  String installerUninstallRemoving(Object step, Object title);

  /// Uninstall success notice
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — removed.'**
  String installerUninstallRemoved(Object step, Object title);

  /// Uninstall error notice
  ///
  /// In en, this message translates to:
  /// **'Step {step}: uninstall error — {output}'**
  String installerUninstallError(Object step, Object output);

  /// Verification CheckError
  ///
  /// In en, this message translates to:
  /// **'Step {step} «{title}»: goal check not achievable — {describe}. Installation not started, LLM not called.'**
  String installerVerifyGoalNotAchievable(Object step, Object title, Object describe);

  /// Goal not achieved after commands
  ///
  /// In en, this message translates to:
  /// **'Step {step} «{title}»: commands executed, but goal check failed — {describe}.'**
  String installerVerifyGoalFailed(Object step, Object title, Object describe);

  /// Precheck passed after retry
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — goal check passed, step already completed.'**
  String installerPrecheckPassed(Object step, Object title);

  /// Precheck already installed
  ///
  /// In en, this message translates to:
  /// **'Step {step}: {title} — already installed, skipped.'**
  String installerPrecheckAlreadyInstalled(Object step, Object title);

  /// Precheck CheckError
  ///
  /// In en, this message translates to:
  /// **'Step {step} «{title}»: check not achievable — {describe}. Installation not started, LLM not called.'**
  String installerPrecheckNotAchievable(Object step, Object title, Object describe);

  /// User cancelled command execution
  ///
  /// In en, this message translates to:
  /// **'Step {step}: command execution cancelled by user.'**
  String installerCommandCancelled(Object step);

  /// LLM fix retry limit reached
  ///
  /// In en, this message translates to:
  /// **'LLM fix: limit of \$kMaxLlmFixAttempts fix attempts exceeded. Last error: {output}. Fix manually or tap «Retry».'**
  String installerLlmFixLimitExceeded(Object output);

  /// RAG command loading error during retry
  ///
  /// In en, this message translates to:
  /// **'Could not get step commands from RAG: {error}'**
  String installerStepRagLoadFailed(String error);

  /// Title of the public key dialog in add server screen
  ///
  /// In en, this message translates to:
  /// **'Public key'**
  String get publicKeyDialogTitle;

  /// Hint text in the public key dialog
  ///
  /// In en, this message translates to:
  /// **'Add this line to ~/.ssh/authorized_keys on the server (if there\'s no bootstrap password).'**
  String get publicKeyDialogHint;

  /// SnackBar when trying to delete a protected domain
  ///
  /// In en, this message translates to:
  /// **'This domain cannot be deleted'**
  String get domainCannotBeDeleted;

  /// Select button label
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get select;

  /// Done button label
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// Uninstall step confirmation dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete step {step}?'**
  String uninstallStepConfirmTitle(Object step);

  /// Uninstall step confirmation dialog message
  ///
  /// In en, this message translates to:
  /// **'Uninstall commands will be executed for \"{title}\". Step settings and data will be removed.'**
  String uninstallStepConfirmMessage(Object title);

  /// Reset installation confirmation dialog title
  ///
  /// In en, this message translates to:
  /// **'Reset installation?'**
  String get resetInstallConfirmTitle;

  /// Reset installation confirmation dialog message
  ///
  /// In en, this message translates to:
  /// **'Current step state and entered parameters will be reset.'**
  String get resetInstallConfirmMessage;

  /// Reset installation confirmation dialog button label
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get resetInstallButton;

  /// Loading indicator text while loading installer plan
  ///
  /// In en, this message translates to:
  /// **'Loading installation plan from RAG…'**
  String get installerLoadingPlan;

  /// Fallback error message when installer has no specific loadError
  ///
  /// In en, this message translates to:
  /// **'Could not load installation plan'**
  String get installerLoadErrorFallback;

  /// Title of the environment check expansion tile
  ///
  /// In en, this message translates to:
  /// **'Environment check'**
  String get environmentCheckTitle;

  /// Retry button in installer connection banner
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get installerRetryButton;

  /// Cancel button in installer parameter dialog
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get installerParamDialogCancel;

  /// Error when a required parameter is not set
  ///
  /// In en, this message translates to:
  /// **'Parameter <\$name> not set'**
  String paramNotSet(String name);

  /// Error when server-mode parameter has invalid value
  ///
  /// In en, this message translates to:
  /// **'Parameter <server-mode> must be vps or nat; got: \$value'**
  String paramServerModeInvalid(String value);

  /// Error when address parameter has invalid value
  ///
  /// In en, this message translates to:
  /// **'Parameter <\$name> must be: \$expected; got: \$value'**
  String paramAddressInvalid(String name, String expected, String value);

  /// Expected format hint for public-ip parameter
  ///
  /// In en, this message translates to:
  /// **'IPv4 or domain (e.g. sip.solplatform.pro)'**
  String get paramPublicIpHint;

  /// Expected format hint for private-ip parameter
  ///
  /// In en, this message translates to:
  /// **'IPv4 address (e.g. 153.51.182.155)'**
  String get paramPrivateIpHint;

  /// Error when models endpoint returns unexpected format
  ///
  /// In en, this message translates to:
  /// **'Unexpected response format from provider'**
  String get modelsUnexpectedFormat;

  /// 401/403 error from models endpoint
  ///
  /// In en, this message translates to:
  /// **'Access denied for \$endpoint. Check API key.'**
  String modelsAccessDenied(String endpoint);

  /// 404 error from models endpoint
  ///
  /// In en, this message translates to:
  /// **'Models endpoint not found at \$endpoint'**
  String modelsEndpointNotFound(String endpoint);

  /// 429 error from models endpoint
  ///
  /// In en, this message translates to:
  /// **'Too many requests to \$endpoint. Try again later.'**
  String modelsTooManyRequests(String endpoint);

  /// Connection error from models endpoint
  ///
  /// In en, this message translates to:
  /// **'Could not connect to \$endpoint. Check internet connection.'**
  String modelsConnectionFailed(String endpoint);

  /// Generic error from models endpoint
  ///
  /// In en, this message translates to:
  /// **'Error requesting models from \$endpoint: \$error'**
  String modelsRequestError(String endpoint, String error);

  /// SnackBar message after pasting text in terminal
  ///
  /// In en, this message translates to:
  /// **'Pasted: {text}'**
  String terminalPasteResult(String text);

  /// Generic error snackbar in servers screen
  ///
  /// In en, this message translates to:
  /// **'Error: \$error'**
  String serversGenericError(String error);

  /// Menu item to show public key in server context menu
  ///
  /// In en, this message translates to:
  /// **'Public key'**
  String get serverPublicKeyMenuItem;

  /// Connection banner connecting state
  ///
  /// In en, this message translates to:
  /// **'Connecting to server…'**
  String get bannerConnecting;

  /// Connection banner error state
  ///
  /// In en, this message translates to:
  /// **'Connection error: {error}'**
  String bannerConnectionError(String error);

  /// No description provided for @bannerDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected to server'**
  String get bannerDisconnected;

  /// Title for the user input dialog
  ///
  /// In en, this message translates to:
  /// **'Parameter required: {field}'**
  String paramRequiredTitle(String field);

  /// Label for custom answer input
  ///
  /// In en, this message translates to:
  /// **'Or enter your answer:'**
  String get orEnterAnswer;

  /// Hint for custom answer text field
  ///
  /// In en, this message translates to:
  /// **'Custom answer...'**
  String get customAnswerHint;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Password (no single quotes)'**
  String get passwordHint;

  /// Status label for pending step
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get installerStepPending;

  /// No description provided for @installerStepRunning.
  ///
  /// In en, this message translates to:
  /// **'Running...'**
  String get installerStepRunning;

  /// Title for domain parameter dialog
  ///
  /// In en, this message translates to:
  /// **'Server Domain'**
  String get installerParamDomainTitle;

  /// Description for domain parameter
  ///
  /// In en, this message translates to:
  /// **'Identity domain for the server (e.g., sip.solplatform.pro) — a TLS certificate is issued for it and the exchange is configured.'**
  String get installerParamDomainPrompt;

  /// Title for server-mode parameter dialog
  ///
  /// In en, this message translates to:
  /// **'Server Mode (VPS / NAT)'**
  String get installerParamServerModeTitle;

  /// Description for server-mode parameter
  ///
  /// In en, this message translates to:
  /// **'Select server mode: regular VPS with public IP (TURN external-ip=public IP) or server behind NAT (TURN external-ip=public IP/private IP).'**
  String get installerParamServerModePrompt;

  /// Title for public-ip parameter dialog
  ///
  /// In en, this message translates to:
  /// **'Public Address (IPv4 or domain)'**
  String get installerParamPublicIpTitle;

  /// Description for public-ip parameter
  ///
  /// In en, this message translates to:
  /// **'Public server address: IPv4 or domain (e.g., sip.solplatform.pro). Domain is needed for SSL/TLS certificate.'**
  String get installerParamPublicIpPrompt;

  /// Title for private-ip parameter dialog
  ///
  /// In en, this message translates to:
  /// **'Private IPv4 (NAT)'**
  String get installerParamPrivateIpTitle;

  /// Description for private-ip parameter
  ///
  /// In en, this message translates to:
  /// **'Private IPv4 of the server in the local network/NAT (e.g., 10.130.0.10).'**
  String get installerParamPrivateIpPrompt;

  /// Title for app-password parameter dialog
  ///
  /// In en, this message translates to:
  /// **'MySQL password for xmobile_sip'**
  String get installerParamAppPasswordTitle;

  /// Description for app-password parameter
  ///
  /// In en, this message translates to:
  /// **'Choose a password for the MySQL user xmobile_sip (Admin/application).'**
  String get installerParamAppPasswordPrompt;

  /// Title for flexisip-password parameter dialog
  ///
  /// In en, this message translates to:
  /// **'MySQL password (Flexisip / xmobile-admin)'**
  String get installerParamFlexisipPasswordTitle;

  /// Description for flexisip-password parameter
  ///
  /// In en, this message translates to:
  /// **'Choose a password for MySQL users (xmobile_sip and flexisip) — needed by Flexisip and DSN xmobile-admin.'**
  String get installerParamFlexisipPasswordPrompt;

  /// Title for admin-password parameter dialog
  ///
  /// In en, this message translates to:
  /// **'xmobile-admin administrator password'**
  String get installerParamAdminPasswordTitle;

  /// Description for admin-password parameter
  ///
  /// In en, this message translates to:
  /// **'Choose a password for the xmobile-admin administrator (login: admin) — also used to log in to the SolSIP client.'**
  String get installerParamAdminPasswordPrompt;

  /// Title for admin-url parameter dialog
  ///
  /// In en, this message translates to:
  /// **'xmobile-admin URL'**
  String get installerParamAdminUrlTitle;

  /// Description for admin-url parameter
  ///
  /// In en, this message translates to:
  /// **'xmobile-admin URL (e.g., https://<domain>:8092).'**
  String get installerParamAdminUrlPrompt;

  /// Title for unknown parameter
  ///
  /// In en, this message translates to:
  /// **'Parameter {name}'**
  String installerParamUnknownTitle(String name);

  /// Description for unknown parameter
  ///
  /// In en, this message translates to:
  /// **'Value for parameter <{name}>.'**
  String installerParamUnknownPrompt(String name);

  /// VPS choice in server-mode dialog
  ///
  /// In en, this message translates to:
  /// **'Regular VPS (public IP, no NAT)'**
  String get installerParamVpsChoice;

  /// NAT choice in server-mode dialog
  ///
  /// In en, this message translates to:
  /// **'Behind NAT (private IP; TURN external-ip=public/private)'**
  String get installerParamNatChoice;

  /// Empty value error
  ///
  /// In en, this message translates to:
  /// **'Value cannot be empty'**
  String get installerParamEmptyValue;

  /// Invalid public IP error
  ///
  /// In en, this message translates to:
  /// **'Specify IPv4 or domain (e.g., sip.solplatform.pro)'**
  String get installerParamPublicIpInvalid;

  /// Invalid private IP error
  ///
  /// In en, this message translates to:
  /// **'IPv4 address required, e.g. 153.51.182.155'**
  String get installerParamPrivateIpInvalid;

  /// Install screen title with domain name
  ///
  /// In en, this message translates to:
  /// **'Install: {domainName}'**
  String installerDialogTitle(String domainName);

  /// Install screen title without domain name
  ///
  /// In en, this message translates to:
  /// **'Install domain'**
  String get installerDomainOnly;

  /// Reset installation button tooltip
  ///
  /// In en, this message translates to:
  /// **'Reset installation'**
  String get installerResetTooltip;

  /// Environment check updated label
  ///
  /// In en, this message translates to:
  /// **'updated {stamp}'**
  String installerEnvironmentUpdated(String stamp);

  /// Notices panel title
  ///
  /// In en, this message translates to:
  /// **'Help & messages ({count})'**
  String installerNoticesTitle(int count);

  /// Commands block label
  ///
  /// In en, this message translates to:
  /// **'Commands ({count})'**
  String installerCommandsLabel(int count);

  /// Output lines counter
  ///
  /// In en, this message translates to:
  /// **'({count} lines)'**
  String installerOutputLines(int count);

  /// Parameter label in dialog
  ///
  /// In en, this message translates to:
  /// **'Parameter <{name}>'**
  String installerParamLabel(String name);
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {


  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en': return AppLocalizationsEn();
    case 'ru': return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}
