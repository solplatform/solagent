import '../../../../l10n/l10n.dart';

/// Запрос значения параметра установки у пользователя.
class InstallerParameterRequest {
  final String name;
  final String prompt;
  final bool isPassword;
  final String? initialValue;
  final List<String>? choices;

  const InstallerParameterRequest({
    required this.name,
    required this.prompt,
    required this.isPassword,
    this.initialValue,
    this.choices,
  });
}

/// Каталог известных параметров установки Flexisip: алиасы, подсказки,
/// парольность и значения по умолчанию.
class InstallerParameterCatalog {
  static const _aliases = <String, String>{
    'identity-domain': 'domain',
    'sip-domain': 'domain',
    'admin-host': 'domain',
    'password': 'admin-password',
    'xmobile-admin-password': 'admin-password',
  };

  static final _ipv4Pattern = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');
  static final _hostnamePattern = RegExp(
    r'^(?=.{1,253}$)([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$',
  );

  static String canonical(String rawName) => _aliases[rawName] ?? rawName;

  static bool isPassword(String name) => name.contains('password');

  static List<String>? choicesFor(String name) =>
      name == 'server-mode' ? const ['vps', 'nat'] : null;

  static String choiceLabel(String name, String value, AppLocalizations l10n) {
    if (name == 'server-mode') {
      return value == 'nat'
          ? l10n.installerParamNatChoice
          : l10n.installerParamVpsChoice;
    }
    return value;
  }

  static bool isIpParameter(String name) =>
      name == 'private-ip' || name == 'server-ip' || name == 'node-ip';

  /// Параметр публичного адреса: допускает IPv4 или домен (домен важен для TLS).
  static bool isAddressParameter(String name) =>
      name == 'public-ip' || isIpParameter(name);

  static bool isValidIpv4(String value) {
    final match = _ipv4Pattern.firstMatch(value.trim());
    if (match == null) return false;
    for (var i = 1; i <= 4; i++) {
      final part = int.tryParse(match.group(i)!);
      if (part == null || part < 0 || part > 255) return false;
    }
    return true;
  }

  static bool isValidHostname(String value) =>
    _hostnamePattern.hasMatch(value.trim());

  static bool isValidAddress(String name, String value) {
    if (isValidIpv4(value)) return true;
    return name == 'public-ip' && isValidHostname(value);
  }

  static String promptFor(String name, AppLocalizations l10n) {
    switch (name) {
      case 'domain':
        return l10n.installerParamDomainPrompt;
      case 'server-mode':
        return l10n.installerParamServerModePrompt;
      case 'public-ip':
        return l10n.installerParamPublicIpPrompt;
      case 'private-ip':
        return l10n.installerParamPrivateIpPrompt;
      case 'app-password':
        return l10n.installerParamAppPasswordPrompt;
      case 'flexisip-password':
        return l10n.installerParamFlexisipPasswordPrompt;
      case 'admin-password':
        return l10n.installerParamAdminPasswordPrompt;
      case 'admin-url':
        return l10n.installerParamAdminUrlPrompt;
      default:
        return l10n.installerParamUnknownPrompt(name);
    }
  }

  /// Заголовок диалога параметра (человекочитаемый).
  static String titleFor(String name, AppLocalizations l10n) {
    switch (name) {
      case 'domain':
        return l10n.installerParamDomainTitle;
      case 'server-mode':
        return l10n.installerParamServerModeTitle;
      case 'public-ip':
        return l10n.installerParamPublicIpTitle;
      case 'private-ip':
        return l10n.installerParamPrivateIpTitle;
      case 'app-password':
        return l10n.installerParamAppPasswordTitle;
      case 'flexisip-password':
        return l10n.installerParamFlexisipPasswordTitle;
      case 'admin-password':
        return l10n.installerParamAdminPasswordTitle;
      case 'admin-url':
        return l10n.installerParamAdminUrlTitle;
      default:
        return l10n.installerParamUnknownTitle(name);
    }
  }

  static String? initialValueFor(String name, Map<String, String> known) {
    if (name == 'server-mode') return 'vps';
    if (name == 'admin-url') {
      final domain = known['domain'];
      if (domain != null && domain.isNotEmpty) return 'https://$domain:8092';
    }
    return null;
  }
}
