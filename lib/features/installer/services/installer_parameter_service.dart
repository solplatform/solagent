import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../domain_ops/parsing/placeholder_resolver.dart';
import '../models/installer_parameter.dart';

/// Колбэк запроса значения параметра у UI.
typedef InstallerParameterRequester = Future<String?> Function(
  InstallerParameterRequest request,
);

/// Хранит значения параметров установки в памяти на сессию и подставляет
/// их в команды/тексты. Пароли никогда не сохраняются на диск.
class InstallerParameterService {
  final InstallerParameterRequester _requester;
  final PlaceholderResolver _resolver;
  final String? profileId;
  final Map<String, String> _values = {};
  bool _loaded = false;

  InstallerParameterService({
    required InstallerParameterRequester requester,
    PlaceholderResolver? resolver,
    this.profileId,
  })  : _requester = requester,
        _resolver = resolver ?? PlaceholderResolver();

  Map<String, String> get values => Map.unmodifiable(_values);

  String? get _storageKey =>
      profileId == null ? null : 'installer_params_v1_$profileId';

  /// Восстановить введённые ранее параметры (включая пароли) с диска.
  Future<void> load() async {
    if (_loaded || profileId == null) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey!);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw);
      if (data is Map<String, dynamic>) {
        for (final entry in data.entries) {
          final value = entry.value;
          if (value is String && value.isNotEmpty) {
            _values.putIfAbsent(entry.key, () => value);
          }
        }
      }
    } catch (e) {
      debugPrint('[Installer] load params failed: $e');
    }
  }

  Future<void> _save() async {
    if (profileId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey!, jsonEncode(_values));
    } catch (e) {
      debugPrint('[Installer] save params failed: $e');
    }
  }

  Future<String> resolve(String text) =>
      _resolver.resolveAll(text, _ask);

  Future<void> ensureDomain() async {
    await _ask('domain');
  }

  String substituteKnown(String text) =>
      _resolver.substituteKnown(text, _values);

  Future<void> clear() async {
    _values.clear();
    if (profileId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey!);
    } catch (_) {}
  }

  Future<String> _ask(String rawName) async {
    final name = InstallerParameterCatalog.canonical(rawName);
    final cached = _values[name];
    if (cached != null && cached.isNotEmpty) return cached;

    final request = InstallerParameterRequest(
      name: name,
      prompt: InstallerParameterCatalog.promptFor(name),
      isPassword: InstallerParameterCatalog.isPassword(name),
      initialValue: InstallerParameterCatalog.initialValueFor(name, _values),
    );
    final value = await _requester(request);
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      throw Exception('Параметр <$rawName> не задан');
    }
    _values[name] = trimmed;
    debugPrint(
      '[Installer] param $name=${request.isPassword ? '***' : trimmed}',
    );
    unawaited(_save());
    return trimmed;
  }
}
