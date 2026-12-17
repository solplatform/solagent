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
  };

  static String canonical(String rawName) => _aliases[rawName] ?? rawName;

  static bool isPassword(String name) => name.contains('password');

  static String promptFor(String name) {
    switch (name) {
      case 'domain':
        return 'Identity-домен сервера (например, sip.example.com) — на него настраивается обменник.';
      case 'public-ip':
        return 'Публичный IP-адрес сервера (A-запись identity-домена).';
      case 'private-ip':
        return 'Приватный IP сервера (для lab за NAT; Enter — как public-ip).';
      case 'app-password':
        return 'Придумайте пароль пользователя MySQL xmobile_sip (Admin/приложение).';
      case 'flexisip-password':
        return 'Придумайте пароль пользователя MySQL flexisip.';
      case 'admin-password':
        return 'Придумайте пароль главного администратора (логин admin).';
      case 'hash':
        return 'X-Access-Hash (из register-env узла).';
      case 'project-number':
        return 'Номер проекта Firebase (project_number).';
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
