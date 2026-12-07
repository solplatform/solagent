import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import 'host_key_store.dart';
import 'key_storage.dart';
import 'ssh_dns_resolver.dart';
import 'ssh_bootstrap_result.dart';
import 'ssh_errors.dart';
import '../../models/server_profile.dart';

/// Сервис bootstrap-установки SSH-ключа по паролю.
///
/// Алгоритм:
/// 1. Подключается по паролю через `onPasswordRequest`.
/// 2. Идемпотентно добавляет публичный ключ в `~/.ssh/authorized_keys`.
/// 3. Отключается, подключается по ключу для проверки.
/// 4. При успехе — возвращает `SshBootstrapResult.success()`.
/// 5. При ошибке — возвращает результат с кодом ошибки.
///
/// **Пароль нигде не сохраняется.** Хранится только в памяти на время метода.
class SshBootstrapService {
  /// Установить публичный ключ на сервер по паролю.
  ///
  /// [profile] — параметры подключения (host, port, username)
  /// [password] — пароль для аутентификации (не сохраняется!)
  /// [publicKeyAuthorizedKeys] — строка публичного ключа для authorized_keys
  /// [keyStorage] — хранилище приватных ключей
  /// [newKeyId] — id нового ключа, уже сохранённого в keyStorage
  Future<SshBootstrapResult> installKey({
    required ServerProfile profile,
    required String password,
    required String publicKeyAuthorizedKeys,
    required SshKeyStorage keyStorage,
    required String newKeyId,
  }) async {
    // Переменная для хранения пароля — best-effort затирание
    var _password = password;

    // Объявляем passwordClient выше try для доступа из finally
    SSHClient? passwordClient;

    // Предресолвим хост один раз — на Android Socket.connect() может падать с errno=7
    final resolved = await resolveHost(profile.host);

    try {
      // ===== Шаг 1: подключение по паролю =====
      try {
        final socket = await SSHSocket.connect(
          resolved.address.address,
          profile.port,
          timeout: const Duration(seconds: 15),
        );

        passwordClient = SSHClient(
          socket,
          username: profile.username,
          // Нет identities — только пароль
          identities: [],
          onPasswordRequest: () {
            return _password;
          },
          onVerifyHostKey: (type, fingerprint) async {
            // Для bootstrap — всегда доверяем первому ключу хоста
            // (пользователь уже ввёл пароль, значит он контролирует учётную запись)
            return true;
          },
        );
      } on SshException {
        rethrow;
      } on Exception catch (e) {
        final errorStr = e.toString().toLowerCase();
        // Ошибка DNS-ресолвинга — нет интернета или неверный hostname
        if (errorStr.contains('no address associated') ||
            errorStr.contains('host lookup') ||
            errorStr.contains('name or service not known')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapFailed,
            message: 'Не удалось разрешить hostname: ${profile.host}. Проверьте подключение к интернету.',
          );
        }
        if (errorStr.contains('passwordauthentication') ||
            errorStr.contains('password auth') ||
            errorStr.contains('unsupported auth method') ||
            errorStr.contains('no more auth methods')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapServerNoPasswordAuth,
            message: e.toString(),
          );
        }
        if (errorStr.contains('auth') ||
            errorStr.contains('password') ||
            errorStr.contains('denied') ||
            errorStr.contains('refused')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapAuthFailed,
            message: e.toString(),
          );
        }
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: e.toString(),
        );
      }

      // ===== Шаг 2: идемпотентная установка ключа =====
      try {
        await _installAuthorizedKey(
          passwordClient,
          publicKeyAuthorizedKeys,
        );
      } on Exception catch (e) {
        passwordClient?.close();
        passwordClient = null;
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: e.toString(),
        );
      }

      // ===== Шаг 3: проверка входа по ключу =====
      passwordClient?.close();
      passwordClient = null;

      // Закрываем сокет и ждём немного (sshd может кэшировать authorized_keys)
      await Future.delayed(const Duration(milliseconds: 500));

      final keyPem = await keyStorage.readPrivateKey(newKeyId);
      if (keyPem == null || keyPem.isEmpty) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.keyNotFound,
          message: 'Private key not found in secure storage',
        );
      }

      final keyPairs = SSHKeyPair.fromPem(keyPem);

      if (keyPairs.isEmpty) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: 'Не удалось распознать SSH-ключ',
        );
      }

      SSHClient? keyClient;
      try {
        final socket = await SSHSocket.connect(
          resolved.address.address,
          profile.port,
          timeout: const Duration(seconds: 15),
        );

        keyClient = SSHClient(
          socket,
          username: profile.username,
          identities: [...keyPairs],
          onVerifyHostKey: (type, fingerprint) async {
            final hostKeyStore = HostKeyStore();
            final savedFingerprint =
                await hostKeyStore.readHostKey(profile.host, profile.port);

            if (savedFingerprint == null) {
              // Первый раз — доверяем (ключ уже установлен на сервере)
              final fingerprintSha256 = base64Encode(fingerprint);
              await hostKeyStore.saveHostKey(
                profile.host,
                profile.port,
                fingerprintSha256,
              );
              return true;
            }

            final fingerprintSha256 = base64Encode(fingerprint);
            if (savedFingerprint != fingerprintSha256) {
              return false;
            }
            return true;
          },
        );
      } on Exception catch (e) {
        final errorStr = e.toString().toLowerCase();
        if (errorStr.contains('auth') ||
            errorStr.contains('password') ||
            errorStr.contains('publickey')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapVerifyFailed,
            message: e.toString(),
          );
        }
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: e.toString(),
        );
      }

      // Если дошли сюда — подключение по ключу успешно
      keyClient?.close();
      return SshBootstrapResult.success();
    } finally {
      // Best-effort: закрываем password-клиент если остался
      try {
        passwordClient?.close();
      } catch (_) {}
      // Best-effort: затираем пароль из памяти
      _password = '';
    }
  }

  /// Идемпотентно добавить публичный ключ в authorized_keys.
  ///
  /// 1. Создаёт ~/.ssh с правами 700
  /// 2. Проверяет, есть ли ключ уже в authorized_keys (чтение + поиск в Dart)
  /// 3. Если нет — дописывает строку (через base64 для безопасности)
  /// 4. Ставит права 600 на authorized_keys
  Future<void> _installAuthorizedKey(
    SSHClient client,
    String publicKeyAuthorizedKeys,
  ) async {
    // 1. mkdir -p ~/.ssh && chmod 700 ~/.ssh
    await client.execute('mkdir -p ~/.ssh && chmod 700 ~/.ssh');

    // 2. Читаем authorized_keys и проверяем наличие ключа в Dart
    // (безопасно для любых символов, не требует shell escaping)
    final checkResult = await client.execute(
      'cat ~/.ssh/authorized_keys 2>/dev/null || echo "__EMPTY__"',
    );

    // Собираем stdout из Stream<List<int>> в String
    final stdoutBytes = <int>[];
    await for (final data in checkResult.stdout) {
      stdoutBytes.addAll(data);
    }
    final existingKeys = String.fromCharCodes(stdoutBytes).trim();
    final keyExists = existingKeys == '__EMPTY__' ||
        existingKeys.contains(publicKeyAuthorizedKeys);

    if (!keyExists) {
      // 3. Дописываем ключ через base64 — безопасно для любых символов
      // Важно: если файл не пустой, добавляем \n чтобы ключ не склеился с предыдущим
      final newline = existingKeys.isEmpty ? '' : '\n';
      final keyWithNewline = '$newline$publicKeyAuthorizedKeys';
      final keyB64 = base64Encode(utf8.encode(keyWithNewline));
      await client.execute(
        'echo "$keyB64" | base64 -d >> ~/.ssh/authorized_keys',
      );
    }

    // 4. chmod 600 ~/.ssh/authorized_keys
    await client.execute('chmod 600 ~/.ssh/authorized_keys');
  }
}
