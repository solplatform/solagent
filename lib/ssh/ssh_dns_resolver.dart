import 'dart:io';

/// Результат предресолвинга хоста.
class HostResolution {
  /// Разрешённый IP-адрес (IPv4 или IPv6).
  final InternetAddress address;

  /// Исходный hostname (для логов).
  final String hostname;

  const HostResolution({
    required this.address,
    required this.hostname,
  });

  @override
  String toString() => 'HostResolution($hostname -> ${address.address})';
}

/// Предресолвит hostname в IP-адрес.
///
/// На Android `Socket.connect()` делает DNS-ресолвинг внутри,
/// что может падать с `errno = 7` (No address associated with hostname).
/// Этот метод делает DNS-ресолвинг явно, где ошибка обрабатывается корректно.
///
/// Возвращает первый IPv4-адрес, либо первый IPv6, если IPv4 нет.
/// Бросает [SocketException] при отсутствии интернета или неверном hostname.
Future<HostResolution> resolveHost(String hostname) async {
  // Уже IP-адрес — ничего не делаем
  try {
    final ip = InternetAddress(hostname);
    if (ip.rawAddress.isNotEmpty) {
      return HostResolution(address: ip, hostname: hostname);
    }
  } catch (_) {}

  // Ресолвим hostname
  final addresses = await InternetAddress.lookup(hostname);

  if (addresses.isEmpty) {
    throw SocketException(
      'No address associated with hostname',
      osError: OSError('No address associated with hostname', 7),
    );
  }

  // Приоритет IPv4
  final ipv4 = addresses.firstWhere(
    (a) => a.type == InternetAddressType.IPv4,
    orElse: () => addresses.first,
  );

  return HostResolution(address: ipv4, hostname: hostname);
}
