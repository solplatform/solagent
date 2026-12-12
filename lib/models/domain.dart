/// Immutable модель домена.
///
/// Хранит отображаемое имя и фактическое значение домена, используемое
/// для формирования URL запросов к бэкенду (например, /api/chat).
/// Может быть привязан к LLM-профилю через [llmProfileId].
/// Флаг [isNoRag] означает, что домен не использует RAG и не может быть удалён.
class Domain {
  final String id;
  final String name; // отображаемое имя, например "Flexisip"
  final String value; // фактическое значение для /api/chat, например "flexisip"
  final String? llmProfileId; // ссылка на LlmProfile.id, может быть null
  final bool isNoRag; // защищённый домен без RAG (нельзя удалить)
  final DateTime createdAt;

  const Domain({
    required this.id,
    required this.name,
    required this.value,
    this.llmProfileId,
    this.isNoRag = false,
    required this.createdAt,
  });

  /// Нейтральное имя для хранения в JSON.
  static const String noRagStorageName = 'no-rag-domain';

  /// Получение отображаемого имени домена с учётом локализации.
  ///
  /// Если домен — защищённый без RAG (name == noRagStorageName),
  /// возвращает локализованное название из [l10n], иначе возвращает [name].
  String displayName(Object l10n) {
    if (name == noRagStorageName) {
      // Динамический вызов l10n.noRagDomainName — работает с ARB-генерацией
      try {
        final map = l10n as dynamic;
        return map.noRagDomainName;
      } catch (_) {}
      return 'No RAG';
    }
    return name;
  }

  /// Сериализация в JSON для хранения в SharedPreferences.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'value': value,
      'llmProfileId': llmProfileId,
      'isNoRag': isNoRag,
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
      isNoRag: json['isNoRag'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '')
          ?? DateTime.now(),
    );
  }

  Domain copyWith({
    String? id,
    String? name,
    String? value,
    String? llmProfileId,
    bool? isNoRag,
    DateTime? createdAt,
  }) {
    return Domain(
      id: id ?? this.id,
      name: name ?? this.name,
      value: value ?? this.value,
      llmProfileId: llmProfileId ?? this.llmProfileId,
      isNoRag: isNoRag ?? this.isNoRag,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() =>
      'Domain(name=$name, value=$value, llmProfileId=$llmProfileId, isNoRag=$isNoRag)';
}
