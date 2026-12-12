import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/domain.dart';

/// Ключ для хранения доменов в SharedPreferences
const _domainsKey = 'domains';

/// Сервис хранения доменов.
///
/// Хранит список доменов как JSON-массив в SharedPreferences.
class DomainStore {
  /// Загрузить все домены
  Future<List<Domain>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_domainsKey);
      if (raw == null || raw.isEmpty) return [];

      final List<dynamic> jsonList = jsonDecode(raw) as List<dynamic>;
      return jsonList
          .map((e) => Domain.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Сохранить домен (добавляет или обновляет по id)
  Future<void> save(Domain domain) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final domains = await loadAll();

      // Удаляем старый с таким же id если есть
      domains.removeWhere((d) => d.id == domain.id);

      // Добавляем новый
      domains.add(domain);

      // Сохраняем
      await prefs.setString(
        _domainsKey,
        jsonEncode(domains.map((d) => d.toJson()).toList()),
      );
    } catch (e) {
      // ignore
    }
  }

  /// Удалить домен по id
  ///
  /// При удалении домена LLM-профиль НЕ удаляется — он может использоваться
  /// другими доменами.
  /// Защищённые домены (isNoRag) удалить нельзя.
  Future<bool> delete(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final domains = await loadAll();

      final domain = domains.firstWhere(
        (d) => d.id == id,
        orElse: () => throw StateError('Domain not found: $id'),
      );

      // Защищённые домены удалить нельзя
      if (domain.isNoRag) return false;

      domains.removeWhere((d) => d.id == id);

      await prefs.setString(
        _domainsKey,
        jsonEncode(domains.map((d) => d.toJson()).toList()),
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Найти домен по id
  Future<Domain?> getById(String id) async {
    final domains = await loadAll();
    return domains.firstWhere(
      (d) => d.id == id,
      orElse: () => throw StateError('Domain not found: $id'),
    );
  }

  /// Очистить все домены
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_domainsKey);
    } catch (e) {
      // ignore
    }
  }

  /// Создать защищённый домен "Без RAG".
  ///
  /// Этот домен не может быть удалён. Проверяется при каждом запуске —
  /// если домен отсутствует, создаётся автоматически.
  ///
  /// Хранит нейтральное имя `no-rag-domain` в JSON, а локализованное
  /// название показывается через `l10n.noRagDomainName` при рендере.
  Future<void> ensureNoRagDomain() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Проверяем, существует ли уже no-rag домен
      final raw = prefs.getString(_domainsKey);
      if (raw != null && raw.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(raw) as List<dynamic>;
        for (final item in jsonList) {
          if (item is Map<String, dynamic> && item['isNoRag'] == true) {
            return; // уже существует
          }
        }
      }

      // Создаём домен с нейтральным именем — локализация применяется при показе
      final noRagDomain = Domain(
        id: const Uuid().v4(),
        name: Domain.noRagStorageName,
        value: 'no-rag',
        llmProfileId: null,
        isNoRag: true,
        createdAt: DateTime.now(),
      );

      // Добавляем в список доменов
      final domains = await loadAll();
      domains.add(noRagDomain);

      await prefs.setString(
        _domainsKey,
        jsonEncode(domains.map((d) => d.toJson()).toList()),
      );
    } catch (e) {
      // ignore
    }
  }

  /// Создать дефолтный домен, если список пуст.
  ///
  /// Вызывается один раз при старте приложения.
  /// Создаёт домен «Flexisip» (value: flexisip) без привязки к LLM-профилю —
  /// пользователь должен привязать профиль самостоятельно.
  Future<void> ensureDefaultDomain() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_domainsKey);
      if (raw != null && raw.isNotEmpty) return; // уже есть домены

      final defaultDomain = Domain(
        id: const Uuid().v4(),
        name: 'Flexisip',
        value: 'flexisip',
        llmProfileId: null,
        createdAt: DateTime.now(),
      );
      await save(defaultDomain);
    } catch (e) {
      // ignore — если не удалось создать, пользователь создаст сам
    }
  }
}

/// Провайдер для DomainStore
final domainStoreProvider = Provider<DomainStore>((ref) {
  return DomainStore();
});
