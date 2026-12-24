import 'package:uuid/uuid.dart';

import '../../ssh/key_generator.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_bootstrap_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../ssh/device_id_manager.dart';
import '../../ssh/ssh_session_password_cache.dart';
import '../../models/server_profile.dart';

/// Результат генерации и сохранения ключа
class KeyGenerationResult {
  final String keyId;
  final GeneratedSshKey sshKey;
  const KeyGenerationResult({
    required this.keyId,
    required this.sshKey,
  });
}

/// Результат bootstrap-установки ключа на сервер
class BootstrapResult {
  final bool success;
  final SshErrorCode? errorCode;
  final String? errorMessage;

  const BootstrapResult.success()
      : success = true, errorCode = null, errorMessage = null;

  const BootstrapResult.failure({
    required this.errorCode,
    this.errorMessage,
  }) : success = false;
}

/// Сервис управления SSH-ключами серверов.
class ServerKeyService {
  final SshKeyStorage keyStorage;
  const ServerKeyService({required this.keyStorage});

  /// Сгенерировать новый ключ и сохранить его
  Future<KeyGenerationResult> generateAndSaveKey() async {
    final deviceId = await DeviceIdManager.getDeviceId();
    final comment = 'solagent@$deviceId';
    final sshKey = SshKeyGenerator.generateEd25519(comment: comment);
    final keyId = const Uuid().v4();
    await keyStorage.savePrivateKey(keyId, sshKey.privateKeyPem);
    return KeyGenerationResult(keyId: keyId, sshKey: sshKey);
  }

  /// Bootstrap-установка ключа на сервер по паролю
  ///
  /// [extraIdentityPaths] — пути из `ssh -i` (пользовательская команда
  /// подключения), используются как локальные ключи для bootstrap.
  Future<BootstrapResult> installKeyOnServer({
    required ServerProfile profile,
    required String password,
    required String publicKey,
    required String keyId,
    List<String> extraIdentityPaths = const [],
  }) async {
    SshSessionPasswordCache.put(
      host: profile.host,
      port: profile.port,
      username: profile.username,
      password: password,
    );
    try {
      final deviceId = await DeviceIdManager.getDeviceId();
      final result = await SshBootstrapService().installKey(
        profile: profile,
        password: password,
        publicKeyAuthorizedKeys: publicKey,
        keyStorage: keyStorage,
        newKeyId: keyId,
        deviceId: deviceId,
        extraIdentityPaths: extraIdentityPaths,
      );
      if (result.success) {
        return const BootstrapResult.success();
      }
      return BootstrapResult.failure(
        errorCode: result.errorCode,
        errorMessage: result.errorMessage,
      );
    } on SshKeyStorageException catch (e) {
      return BootstrapResult.failure(errorCode: e.code, errorMessage: e.rawMessage);
    } on SshException catch (e) {
      return BootstrapResult.failure(
        errorCode: e.code,
        errorMessage: e.rawMessage ?? e.toString(),
      );
    } catch (e) {
      return BootstrapResult.failure(
        errorCode: SshErrorCode.external,
        errorMessage: e.toString(),
      );
    }
  }

  /// Переустановить ключ на существующем сервере
  Future<BootstrapResult> reinstallKey({
    required ServerProfile profile,
    required String password,
    required void Function(ServerProfile) onUpdateProfile,
    required void Function(String) onDeleteOldKey,
  }) async {
    SshSessionPasswordCache.put(
      host: profile.host,
      port: profile.port,
      username: profile.username,
      password: password,
    );
    try {
      final deviceId = await DeviceIdManager.getDeviceId();
      final comment = 'solagent@$deviceId';
      final newKey = SshKeyGenerator.generateEd25519(comment: comment);
      final newKeyId = const Uuid().v4();
      await keyStorage.savePrivateKey(newKeyId, newKey.privateKeyPem);

      final tempProfile = ServerProfile(
        id: newKeyId, label: profile.label,
        host: profile.host, port: profile.port,
        username: profile.username, keyId: newKeyId,
        createdAt: DateTime.now(),
        configureNopasswd: profile.configureNopasswd,
      );

      final result = await SshBootstrapService().installKey(
        profile: tempProfile,
        password: password,
        publicKeyAuthorizedKeys: newKey.publicKeyAuthorizedKeys,
        keyStorage: keyStorage,
        newKeyId: newKeyId,
        deviceId: deviceId,
      );

      if (result.success) {
        onUpdateProfile(profile.copyWith(keyId: newKeyId));
        onDeleteOldKey(profile.keyId);
        return const BootstrapResult.success();
      }

      try { await keyStorage.deletePrivateKey(newKeyId); } catch (_) {}
      return BootstrapResult.failure(
        errorCode: result.errorCode,
        errorMessage: result.errorMessage,
      );
    } on SshKeyStorageException catch (e) {
      return BootstrapResult.failure(errorCode: e.code, errorMessage: e.rawMessage);
    } on SshException catch (e) {
      return BootstrapResult.failure(
        errorCode: e.code,
        errorMessage: e.rawMessage ?? e.toString(),
      );
    } catch (e) {
      return BootstrapResult.failure(
        errorCode: SshErrorCode.external,
        errorMessage: e.toString(),
      );
    }
  }
}