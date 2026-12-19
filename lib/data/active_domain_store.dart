import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'domain_store.dart';

/// Ключ для хранения active domain id в SharedPreferences
const _activeDomainIdKey = 'active_domain_id';

/// Сервис хранения активного домена.
///
/// Хранит ID активного домена (String?) в SharedPreferences.
/// null означает, что активный домен не выбран.
class ActiveDomainStore {
  /// Получить ID активного домена
  Future<String?> getActiveDomainId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeDomainIdKey);
  }

  /// Установить ID активного домена
  Future<void> setActiveDomainId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_activeDomainIdKey);
    } else {
      await prefs.setString(_activeDomainIdKey, id);
    }
  }
}

/// Провайдер для ActiveDomainStore
final activeDomainStoreProvider = Provider<ActiveDomainStore>((ref) {
  return ActiveDomainStore();
});

/// Реактивное состояние активного домена (ID)
final activeDomainStateProvider = StateProvider<String?>((ref) => null);

/// Обновить состояние активного домена из стора.
///
/// Если активный домен не выбран, но домены уже есть — автоматически выбираем
/// первый обычный (не no-rag) домен, чтобы чат сразу был готов к работе.
final refreshActiveDomainProvider = FutureProvider<void>((ref) async {
  final store = ref.read(activeDomainStoreProvider);
  var id = await store.getActiveDomainId();
  if (id == null) {
    final domains = await ref.read(domainStoreProvider).loadAll();
    if (domains.isNotEmpty) {
      final preferred = domains.firstWhere(
        (d) => !d.isNoRag,
        orElse: () => domains.first,
      );
      id = preferred.id;
      await store.setActiveDomainId(id);
    }
  }
  ref.read(activeDomainStateProvider.notifier).state = id;
});

/// Ревизия настроек (домены, LLM-профили, активный домен).
///
/// Инкрементируется после сохранения/удаления настроек, чтобы открытые экраны
/// (главный чат, чат с агентом) перечитали домен/профиль/RAG-статус.
final settingsRevisionProvider = StateProvider<int>((ref) => 0);
