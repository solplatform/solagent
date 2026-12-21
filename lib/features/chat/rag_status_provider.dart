import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/active_domain_store.dart';
import '../../data/domain_store.dart';

/// Модель состояния RAG
class RagState {
  final String? domainName;
  final bool isNoRag;

  const RagState({this.domainName, this.isNoRag = false});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RagState &&
          runtimeType == other.runtimeType &&
          domainName == other.domainName &&
          isNoRag == other.isNoRag;

  @override
  int get hashCode => domainName.hashCode ^ isNoRag.hashCode;
}

/// Провайдер, который отслеживает isNoRag текущего активного домена.
///
/// RAG определяется флагом домена:
/// - isNoRag = true → RAG выключен (retrieve_knowledge недоступен)
/// - isNoRag = false → RAG включён (retrieve_knowledge доступен)
class RagStatusNotifier extends StateNotifier<RagState> {
  final Ref _ref;

  RagStatusNotifier(this._ref) : super(const RagState());

  /// Загрузить isNoRag и имя домена для текущего активного домена.
  ///
  /// Вызывает notifyListeners() **сразу** (state = const RagState()),
  /// затем асинхронно загружает актуальные данные.
  Future<void> load() async {
    // КРИТИЧНО: state = const RagState() ДО await — это вызывает notifyListeners()
    // синхронно, до начала асинхронных операций. Все ref.watch() увидят изменение.
    state = const RagState();

    final activeStore = _ref.read(activeDomainStoreProvider);
    final domainStore = _ref.read(domainStoreProvider);

    final activeId = await activeStore.getActiveDomainId();
    if (activeId == null) {
      return; // state уже const RagState()
    }

    try {
      final domain = await domainStore.getById(activeId);
      state = RagState(
        domainName: domain?.name,
        isNoRag: domain?.isNoRag ?? false,
      );
    } catch (_) {
      state = const RagState();
    }
  }
}

/// Провайдер для отслеживания RAG статуса + имени домена
final ragStatusProvider = StateNotifierProvider<RagStatusNotifier, RagState>((ref) {
  final notifier = RagStatusNotifier(ref);
  // Подписываемся на изменения активного домена
  ref.listen<String?>(
    activeDomainStateProvider,
    (prev, next) {
      if (prev != next) {
        notifier.load();
      }
    },
  );
  // Загружаем при инициализации
  notifier.load();
  return notifier;
});
