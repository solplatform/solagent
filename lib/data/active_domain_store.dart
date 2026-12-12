import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Обновить состояние активного домена из стора
final refreshActiveDomainProvider = FutureProvider<void>((ref) async {
  final store = ref.read(activeDomainStoreProvider);
  final id = await store.getActiveDomainId();
  ref.read(activeDomainStateProvider.notifier).state = id;
});
