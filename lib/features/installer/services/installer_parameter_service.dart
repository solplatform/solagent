import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../domain_ops/parsing/placeholder_resolver.dart';
import '../models/installer_parameter.dart';

/// Колбэк запроса значения параметра у UI.
typedef InstallerParameterRequester = Future<String?> Function(
  InstallerParameterRequest request,
);

/// Хранит значения параметров установки ТОЛЬКО в памяти на сессию и подставляет
/// их в команды/тексты. Ничего не сохраняется на диск: на чистом сервере
/// (и для корректного TLS-домена) параметры запрашиваются заново.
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

  /// Вычистить старые сохранённые параметры (если остались от прошлых версий).
  Future<void> load() async {
    if (_loaded || profileId == null) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey!);
    } catch (e) {
      debugPrint('[Installer] clear old params failed: $e');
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

    // private-ip нужен только для режима NAT; для VPS не спрашиваем.
    if (name == 'private-ip') {
      final mode = _values['server-mode'] ?? await _ask('server-mode');
      if (mode != 'nat') {
        return _values['public-ip'] ?? '0.0.0.0';
      }
    }

    final cached = _values[name];
    if (cached != null &&
        cached.isNotEmpty &&
        (!InstallerParameterCatalog.isAddressParameter(name) ||
            InstallerParameterCatalog.isValidAddress(name, cached))) {
      return cached;
    }
    if (cached != null) _values.remove(name);

    // Публичный адрес по умолчанию совпадает с identity-доменом: A-запись
    // домена указывает на сервер, а скрипты резолвят домен в IPv4. Это не
    // второй SIP-домен, поэтому не спрашиваем его отдельно.
    if (name == 'public-ip') {
      final domain = _values['domain'];
      if (domain != null && domain.isNotEmpty) {
        _values[name] = domain;
        debugPrint('[Installer] param public-ip=$domain (from domain)');
        return domain;
      }
    }

    final request = InstallerParameterRequest(
      name: name,
      prompt: InstallerParameterCatalog.promptFor(name),
      isPassword: InstallerParameterCatalog.isPassword(name),
      initialValue: InstallerParameterCatalog.initialValueFor(name, _values),
      choices: InstallerParameterCatalog.choicesFor(name),
    );
    final value = await _requester(request);
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      throw Exception('Параметр <$rawName> не задан');
    }
    if (name == 'server-mode' && trimmed != 'vps' && trimmed != 'nat') {
      throw Exception('Параметр <server-mode> должен быть vps или nat; получено: $trimmed');
    }
    if (InstallerParameterCatalog.isAddressParameter(name) &&
        !InstallerParameterCatalog.isValidAddress(name, trimmed)) {
      final expected = name == 'public-ip'
          ? 'IPv4 или домен (например, sip.solplatform.pro)'
          : 'IPv4-адрес (например, 153.51.182.155)';
      throw Exception('Параметр <$name> должен быть: $expected; получено: $trimmed');
    }
    _values[name] = trimmed;
    debugPrint(
      '[Installer] param $name=${request.isPassword ? '***' : trimmed}',
    );
    return trimmed;
  }
}
