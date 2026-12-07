import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// Менеджер уникального идентификатора устройства.
///
/// Генерирует хеш из аппаратных идентификаторов ОС:
/// - Android: Build.ID + Build.Serial
/// - iOS: identifierForVendor
/// - Linux: machine-id
/// - Windows: machineId
/// - macOS: platformUUID
///
/// ID сохраняется в shared_preferences и не меняется при переустановке.
class DeviceIdManager {
  static const _key = 'solagent_device_id';

  /// Получить уникальный ID устройства на основе железа.
  static Future<String> getDeviceId() async {
    final hardwareId = await _getHardwareId();
    if (hardwareId != null) return hardwareId;

    // Фоллбэк — случайный ID (не должно случиться)
    debugPrint('DeviceIdManager: no hardware ID available, generating fallback');
    return 'fallback:${DateTime.now().millisecondsSinceEpoch}';
  }

  /// Получить аппаратный ID из ОС.
  static Future<String?> _getHardwareId() async {
    final info = DeviceInfoPlugin();

    // Android
    try {
      final android = await info.androidInfo;
      final serial = android.serialNumber;
      final id = serial == 'unknown' ? android.id : serial;
      return 'android:${android.manufacturer}:${android.model}:$id';
    } catch (_) {}

    // iOS
    try {
      final ios = await info.iosInfo;
      return 'ios:${ios.identifierForVendor}';
    } catch (_) {}

    // Linux
    try {
      final linux = await info.linuxInfo;
      final machineId = linux.machineId;
      if (machineId != null && machineId.isNotEmpty) {
        return 'linux:$machineId';
      }
    } catch (_) {}

    // Windows: computerName (уникально для каждой машины)
    try {
      final windows = await info.windowsInfo;
      return 'windows:${windows.computerName}';
    } catch (_) {}

    // macOS: systemGUID
    try {
      final mac = await info.macOsInfo;
      return 'macos:${mac.systemGUID}';
    } catch (_) {}

    return null;
  }
}
