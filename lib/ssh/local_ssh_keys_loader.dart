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

  /// Загрузить все читаемые незашифрованные приватные ключи из `~/.ssh`.
  ///
  /// [homeDir] — переопределение домашнего каталога (для тестов).
  static Future<List<SSHKeyPair>> load({String? homeDir}) async {
    if (kIsWeb) return const [];
    if (homeDir == null) {
      if (!Platform.isLinux && !Platform.isMacOS && !Platform.isWindows) {
        return const [];
      }
    }

    try {
      final home = homeDir ??
          Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'];
      if (home == null || home.isEmpty) return const [];

      final sshDir = Directory('$home/.ssh');
      if (!await sshDir.exists()) return const [];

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

      final keyPairs = <SSHKeyPair>[];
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
}
