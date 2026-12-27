import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

/// Загружает локальные приватные SSH-ключи пользователя (`~/.ssh/id_*`).
///
/// Нужен для bootstrap-установки ключа приложения на сервер, когда вход по
/// паролю недоступен, но с этой машины пользователь уже заходит на сервер по
/// ключу (как обычный `ssh`). Работает только на desktop (Linux/macOS/Windows);
/// на Android/iOS/web возвращает пустой список.
class LocalSshKeysLoader {
  LocalSshKeysLoader._();

  /// Ключи, которые пробуем в первую очередь (порядок важен).
  static const List<String> preferredNames = [
    'id_ed25519',
    'id_ecdsa',
    'id_rsa',
  ];

  /// Загрузить читаемые незашифрованные приватные ключи.
  ///
  /// [homeDir] — переопределение домашнего каталога (для тестов).
  /// [extraPaths] — дополнительные файлы ключей (например из `ssh -i <file>`;
  ///   `~` раскрывается через домашний каталог). Пробуются ПЕРЕД ключами
  ///   `~/.ssh`. На Android/iOS загружаются только [extraPaths] (локального
  ///   `~/.ssh` там нет).
  static Future<List<SSHKeyPair>> load({
    String? homeDir,
    List<String> extraPaths = const [],
  }) async {
    if (kIsWeb) return const [];

    final home = homeDir ?? _homeDirectory();
    final desktop = homeDir != null ||
        Platform.isLinux ||
        Platform.isMacOS ||
        Platform.isWindows;

    try {
      final keyPairs = await _loadExtra(extraPaths, home);
      if (!desktop || home == null || home.isEmpty) return keyPairs;

      final sshDir = Directory('$home/.ssh');
      if (!await sshDir.exists()) return keyPairs;

      // Собираем кандидатов: сначала предпочтительные, затем остальные
      // id_* (без .pub) — например, кастомные id_ed25519_solplatform.
      final names = <String>[];
      void addName(String name) {
        if (!names.contains(name)) names.add(name);
      }

      for (final name in preferredNames) {
        addName(name);
      }
      await for (final entity in sshDir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isEmpty
            ? ''
            : entity.uri.pathSegments.last;
        if (name.startsWith('id_') && !name.endsWith('.pub')) {
          addName(name);
        }
      }

      for (final name in names) {
        final file = File('${sshDir.path}/$name');
        if (!await file.exists()) continue;
        try {
          final pem = await file.readAsString();
          if (!pem.contains('PRIVATE KEY')) continue;
          final pairs = SSHKeyPair.fromPem(pem);
          if (pairs.isEmpty) continue;
          keyPairs.addAll(pairs);
          debugPrint('[LocalSshKeys] loaded $name (${pairs.length} key pair(s))');
        } catch (e) {
          // Зашифрованный/неподдерживаемый ключ — просто пропускаем.
          debugPrint('[LocalSshKeys] skip $name: $e');
        }
      }
      return keyPairs;
    } catch (e) {
      debugPrint('[LocalSshKeys] load failed: $e');
      return const [];
    }
  }

  /// Домашний каталог текущего пользователя из переменных окружения.
  static String? _homeDirectory() => resolveHomeDir(
        isWindows: Platform.isWindows,
        environment: Platform.environment,
      );

  /// Выбор домашнего каталога по переменным окружения.
  ///
  /// На Windows приоритет у `USERPROFILE`: в Git Bash `HOME` может прийти в
  /// MSYS-виде (`/c/Users/<user>`), и `~/.ssh` по такому пути не находится.
  /// На Linux/macOS приоритет у `HOME`. Вынесено для тестов.
  @visibleForTesting
  static String? resolveHomeDir({
    required bool isWindows,
    required Map<String, String> environment,
  }) {
    final candidates = isWindows
        ? const ['USERPROFILE', 'HOME']
        : const ['HOME', 'USERPROFILE'];
    for (final name in candidates) {
      final value = environment[name];
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  /// Загрузить ключи по явным путям (`-i` / `-o IdentityFile=...`).
  static Future<List<SSHKeyPair>> _loadExtra(
    List<String> paths,
    String? home,
  ) async {
    final keyPairs = <SSHKeyPair>[];
    for (final raw in paths) {
      final resolved = _expandHome(raw.trim(), home);
      if (resolved == null || resolved.isEmpty) continue;
      try {
        final file = File(resolved);
        if (!await file.exists()) {
          debugPrint('[LocalSshKeys] extra key not found: $resolved');
          continue;
        }
        final pem = await file.readAsString();
        if (!pem.contains('PRIVATE KEY')) continue;
        final pairs = SSHKeyPair.fromPem(pem);
        if (pairs.isEmpty) continue;
        keyPairs.addAll(pairs);
        debugPrint(
          '[LocalSshKeys] loaded extra $resolved (${pairs.length} key pair(s))',
        );
      } catch (e) {
        debugPrint('[LocalSshKeys] skip extra $resolved: $e');
      }
    }
    return keyPairs;
  }

  /// `~/foo` / `~\foo` → `<home>/foo`; абсолютные пути без изменений.
  static String? _expandHome(String path, String? home) {
    if (path.isEmpty) return null;
    if (path == '~' || path.startsWith('~/') || path.startsWith('~\\')) {
      if (home == null || home.isEmpty) return null;
      if (path == '~') return home;
      return '$home/${path.substring(2)}';
    }
    return path;
  }
}
