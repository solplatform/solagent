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

  static String choiceLabel(String name, String value) {
    if (name == 'server-mode') {
      return value == 'nat'
          ? 'За NAT (private IP; TURN external-ip=public/private)'
          : 'Обычный VPS (публичный IP, без NAT)';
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

  static String promptFor(String name) {
    switch (name) {
      case 'domain':
        return 'Identity-домен сервера (например, sip.solplatform.pro) — на него выпускается TLS-сертификат и настраивается обменник.';
      case 'server-mode':
        return 'Выберите режим сервера: обычный VPS с публичным IP (TURN external-ip=публичный IP) или сервер за NAT (TURN external-ip=публичный IP/private IP).';
      case 'public-ip':
        return 'Публичный адрес сервера: IPv4 или домен (например, sip.solplatform.pro). Домен нужен для SSL/TLS-сертификата.';
      case 'private-ip':
        return 'Приватный IPv4 сервера в локальной сети/NAT (например, 10.130.0.10).';
      case 'app-password':
        return 'Придумайте пароль пользователя MySQL xmobile_sip (Admin/приложение).';
      case 'flexisip-password':
        return 'Придумайте пароль MySQL-пользователей (xmobile_sip и flexisip) — он нужен Flexisip и DSN xmobile-admin.';
      case 'admin-password':
        return 'Придумайте пароль администратора xmobile-admin (логин admin) — он же используется для входа в клиент SolSIP.';
      case 'admin-url':
        return 'URL xmobile-admin (например, https://<domain>:8092).';
      default:
        return 'Значение параметра <$name>.';
    }
  }

  /// Заголовок диалога параметра (человекочитаемый).
  static String titleFor(String name) {
    switch (name) {
      case 'domain':
        return 'Домен сервера';
      case 'server-mode':
        return 'Режим сервера (VPS / NAT)';
      case 'public-ip':
        return 'Публичный адрес (IPv4 или домен)';
      case 'private-ip':
        return 'Приватный IPv4 (NAT)';
      case 'app-password':
        return 'Пароль MySQL xmobile_sip';
      case 'flexisip-password':
        return 'Пароль MySQL (Flexisip / xmobile-admin)';
      case 'admin-password':
        return 'Пароль администратора xmobile-admin';
      case 'admin-url':
        return 'URL xmobile-admin';
      default:
        return 'Параметр <$name>';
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
