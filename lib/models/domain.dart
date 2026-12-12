/// Immutable модель домена.
///
/// Хранит отображаемое имя и фактическое значение домена, используемое
/// для формирования URL запросов к бэкенду (например, /api/chat).
/// Может быть привязан к LLM-профилю через [llmProfileId].
class Domain {
  final String id;
  final String name; // отображаемое имя, например "Flexisip"
  final String value; // фактическое значение для /api/chat, например "flexisip"
  final String? llmProfileId; // ссылка на LlmProfile.id, может быть null
  final DateTime createdAt;

  const Domain({
    required this.id,
    required this.name,
    required this.value,
    this.llmProfileId,
    required this.createdAt,
  });

  /// Сериализация в JSON для хранения в SharedPreferences.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'value': value,
      'llmProfileId': llmProfileId,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// Десериализация из JSON.
  factory Domain.fromJson(Map<String, dynamic> json) {
    return Domain(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      value: json['value'] as String? ?? '',
      llmProfileId: json['llmProfileId'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '')
          ?? DateTime.now(),
    );
  }

  Domain copyWith({
    String? id,
    String? name,
    String? value,
    String? llmProfileId,
    DateTime? createdAt,
  }) {
    return Domain(
      id: id ?? this.id,
      name: name ?? this.name,
      value: value ?? this.value,
      llmProfileId: llmProfileId ?? this.llmProfileId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() =>
      'Domain(name=$name, value=$value, llmProfileId=$llmProfileId)';
}
