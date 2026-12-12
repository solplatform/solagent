/// Immutable модель LLM-профиля.
///
/// Хранит параметры LLM-провайдера: имя, ID провайдера, модель.
/// Base URL берётся из ProviderPreset по providerId. API-ключ
/// хранится отдельно в secure storage по ключу `api_key_<profileId>`.
class LlmProfile {
  final String id;
  final String name;
  final String providerId;
  final String model;
  final DateTime createdAt;

  const LlmProfile({
    required this.id,
    required this.name,
    required this.providerId,
    required this.model,
    required this.createdAt,
  });

  /// Сериализация в JSON для хранения в SharedPreferences.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'providerId': providerId,
      'model': model,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// Десериализация из JSON.
  factory LlmProfile.fromJson(Map<String, dynamic> json) {
    return LlmProfile(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      providerId: json['providerId'] as String? ?? '',
      model: json['model'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '')
          ?? DateTime.now(),
    );
  }

  LlmProfile copyWith({
    String? id,
    String? name,
    String? providerId,
    String? model,
    DateTime? createdAt,
  }) {
    return LlmProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      providerId: providerId ?? this.providerId,
      model: model ?? this.model,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() =>
      'LlmProfile(name=$name, providerId=$providerId, model=$model)';
}
