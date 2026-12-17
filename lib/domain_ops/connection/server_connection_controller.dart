import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/server_profile.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import '../execution/server_command_runner.dart';

/// Управляет SSH-подключением к серверу для доменных операций.
///
/// Переиспользуется экранами установки/настройки/удаления: подключается по
/// ключу из [SshKeyStorage], отдаёт [runner] для выполнения команд.
class ServerConnectionController extends ChangeNotifier {
  final SshKeyStorage keyStorage;
  final HostKeyStore hostKeyStore;

  SshClientService? _service;
  ServerCommandRunner? _runner;
  StreamSubscription<SshConnectionState>? _stateSub;
  SshConnectionState _state = SshConnectionState.disconnected;
  String? _error;

  ServerConnectionController({
    required this.keyStorage,
    required this.hostKeyStore,
  });

  SshConnectionState get state => _state;
  String? get error => _error;
  bool get isConnected => _state == SshConnectionState.connected;
  ServerCommandRunner? get runner => isConnected ? _runner : null;

  Future<void> connect(
    ServerProfile profile, {
    required Future<bool> Function(String fingerprint) onUnknownHostKey,
    required Future<bool> Function(String saved, String fingerprint)
        onHostKeyMismatch,
  }) async {
    await disconnect();
    _setState(SshConnectionState.connecting, null);

    try {
      final pem = await keyStorage.readPrivateKey(profile.keyId);
      if (pem == null || pem.isEmpty) {
        _setState(SshConnectionState.error, 'SSH-ключ не найден');
        return;
      }

      final service = SshClientService();
      _service = service;
      _runner = SshServerCommandRunner(service);
      _stateSub = service.onStateChanged.listen((newState) {
        if (_state == newState) return;
        _setState(newState, newState == SshConnectionState.error
            ? (_error ?? 'Ошибка SSH-подключения')
            : null);
      });

      await service.connect(
        profile,
        pem,
        onUnknownHostKey: onUnknownHostKey,
        onHostKeyMismatch: onHostKeyMismatch,
      );
    } on SshConnectionException catch (e) {
      _setState(SshConnectionState.error, e.rawMessage ?? e.toString());
    } catch (e) {
      _setState(SshConnectionState.error, e.toString());
    }
  }

  Future<void> disconnect() async {
    await _stateSub?.cancel();
    _stateSub = null;
    final service = _service;
    _service = null;
    _runner = null;
    if (service != null) {
      try {
        await service.dispose();
      } catch (_) {}
    }
    _setState(SshConnectionState.disconnected, null);
  }

  void _setState(SshConnectionState state, String? error) {
    _state = state;
    _error = error;
    notifyListeners();
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _service?.dispose();
    _service = null;
    _runner = null;
    super.dispose();
  }
}
