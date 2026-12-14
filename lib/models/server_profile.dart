/// Immutable-модель профиля SSH-сервера
///
/// Хранит параметры подключения: хост, порт, логин, id SSH-ключа.
/// Сервис хранения профилей (shared_preferences / файл) — в будущем.
class ServerProfile {
  final String id;
  final String label;
  final String host;
  final int port;
  final String username;
  final String keyId;
  final DateTime createdAt;
  final bool configureNopasswd;

  const ServerProfile({
    required this.id,
    required this.label,
    required this.host,
    this.port = 22,
    required this.username,
    required this.keyId,
    required this.createdAt,
    this.configureNopasswd = true,
  });

  /// Сериализация в JSON для будущего хранения
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'host': host,
      'port': port,
      'username': username,
      'keyId': keyId,
      'createdAt': createdAt.toIso8601String(),
      'configureNopasswd': configureNopasswd,
    };
  }

  /// Десериализация из JSON
  factory ServerProfile.fromJson(Map<String, dynamic> json) {
    return ServerProfile(
      id: json['id'] as String,
      label: json['label'] as String,
      host: json['host'] as String,
      port: json['port'] as int? ?? 22,
      username: json['username'] as String,
      keyId: json['keyId'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      configureNopasswd: json['configureNopasswd'] as bool? ?? true,
    );
  }

  ServerProfile copyWith({
    String? id,
    String? label,
    String? host,
    int? port,
    String? username,
    String? keyId,
    DateTime? createdAt,
    bool? configureNopasswd,
  }) {
    return ServerProfile(
      id: id ?? this.id,
      label: label ?? this.label,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      keyId: keyId ?? this.keyId,
      createdAt: createdAt ?? this.createdAt,
      configureNopasswd: configureNopasswd ?? this.configureNopasswd,
    );
  }

  @override
  String toString() =>
      'ServerProfile(label=$label, host=$host, port=$port, user=$username, nopasswd=$configureNopasswd)';
}
