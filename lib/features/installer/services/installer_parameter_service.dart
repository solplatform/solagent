import 'package:flutter/foundation.dart';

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
  final Map<String, String> _values = {};

  InstallerParameterService({
    required InstallerParameterRequester requester,
    PlaceholderResolver? resolver,
  })  : _requester = requester,
        _resolver = resolver ?? PlaceholderResolver();

  Map<String, String> get values => Map.unmodifiable(_values);

  Future<String> resolve(String text) =>
      _resolver.resolveAll(text, _ask);

  Future<void> ensureDomain() async {
    await _ask('domain');
  }

  String substituteKnown(String text) =>
      _resolver.substituteKnown(text, _values);

  void clear() => _values.clear();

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
    return trimmed;
  }
}
