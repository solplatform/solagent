/// Запрос значения параметра установки у пользователя.
class InstallerParameterRequest {
  final String name;
  final String prompt;
  final bool isPassword;
  final String? initialValue;

  const InstallerParameterRequest({
    required this.name,
    required this.prompt,
    required this.isPassword,
    this.initialValue,
  });
}

/// Каталог известных параметров установки Flexisip: алиасы, подсказки,
/// парольность и значения по умолчанию.
class InstallerParameterCatalog {
  static const _aliases = <String, String>{
    'identity-domain': 'domain',
    'password': 'admin-password',
    'xmobile-admin-password': 'admin-password',
  };

  static final _ipv4Pattern = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');

  static String canonical(String rawName) => _aliases[rawName] ?? rawName;

  static bool isPassword(String name) => name.contains('password');

  static bool isIpParameter(String name) =>
      name == 'public-ip' || name == 'private-ip' || name == 'server-ip' || name == 'node-ip';

  static bool isValidIpv4(String value) {
    final match = _ipv4Pattern.firstMatch(value.trim());
    if (match == null) return false;
    for (var i = 1; i <= 4; i++) {
      final part = int.tryParse(match.group(i)!);
      if (part == null || part < 0 || part > 255) return false;
    }
    return true;
  }

  static String promptFor(String name) {
    switch (name) {
      case 'domain':
        return 'Identity-домен сервера (например, sip.example.com) — на него настраивается обменник.';
      case 'public-ip':
        return 'Публичный IPv4-адрес сервера (например, 153.51.182.155) — на него указывает A-запись домена.';
      case 'private-ip':
        return 'Приватный IPv4 сервера (для lab за NAT; Enter — как public-ip).';
      case 'app-password':
        return 'Придумайте пароль пользователя MySQL xmobile_sip (Admin/приложение).';
      case 'flexisip-password':
        return 'Придумайте пароль MySQL-пользователей (xmobile_sip и flexisip).';
      case 'admin-password':
        return 'Придумайте пароль администратора xmobile-admin (логин admin) — он же используется для входа в клиент SolSIP.';
      case 'admin-url':
        return 'URL xmobile-admin (например, https://<domain>:8092).';
      default:
        return 'Значение параметра <$name>.';
    }
  }

  static String? initialValueFor(String name, Map<String, String> known) {
    if (name == 'admin-url') {
      final domain = known['domain'];
      if (domain != null && domain.isNotEmpty) return 'https://$domain:8092';
    } else if (name == 'private-ip') {
      return known['public-ip'];
    }
    return null;
  }
}
