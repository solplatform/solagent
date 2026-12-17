import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/installer_plan.dart';
import '../models/installer_step_status.dart';

/// Сохранённая сессия установки (план + статусы шагов).
class PersistedInstallerSession {
  final InstallerPlan plan;
  final Map<int, InstallerStepStatus> statuses;

  const PersistedInstallerSession({
    required this.plan,
    required this.statuses,
  });
}

/// Хранилище состояния установки в SharedPreferences.
///
/// Ключ привязан к профилю сервера. Команды сохраняются с исходными
/// плейсхолдерами (пароли не попадают на диск).
class InstallerStateStore {
  static const _prefix = 'installer_session_v2_';
  static const _legacyPrefix = 'installer_state_';

  String _key(String profileId) => '$_prefix$profileId';
  String _legacyKey(String profileId) => '$_legacyPrefix$profileId';

  Future<void> save(
    String profileId,
    InstallerPlan plan,
    Map<int, InstallerStepStatus> statuses,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = {
      'version': 2,
      'plan': plan.toJson(),
      'statuses': {
        for (final entry in statuses.entries)
          '${entry.key}': entry.value.name,
      },
    };
    await prefs.setString(_key(profileId), jsonEncode(payload));
    // Удаляем старое состояние (до рефакторинга), чтобы не путать статусы.
    await prefs.remove(_legacyKey(profileId));
  }

  Future<PersistedInstallerSession?> load(String profileId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyKey(profileId));

    final raw = prefs.getString(_key(profileId));
    if (raw == null || raw.isEmpty) return null;

    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final planJson = data['plan'];
      if (planJson is! Map<String, dynamic>) return null;
      final plan = InstallerPlan.fromJson(planJson);

      final statusesRaw = data['statuses'];
      final statuses = <int, InstallerStepStatus>{};
      if (statusesRaw is Map<String, dynamic>) {
        for (final entry in statusesRaw.entries) {
          final step = int.tryParse(entry.key);
          if (step == null) continue;
          var status = parseInstallerStepStatus(entry.value as String?);
          // Прерванные активные шаги при восстановлении считаем pending.
          if (status == InstallerStepStatus.running ||
              status == InstallerStepStatus.fixing) {
            status = InstallerStepStatus.pending;
          }
          statuses[step] = status;
        }
      }
      return PersistedInstallerSession(plan: plan, statuses: statuses);
    } catch (e) {
      debugPrint('[InstallerStateStore] Failed to load state: $e');
      await prefs.remove(_key(profileId));
      return null;
    }
  }

  Future<void> clear(String profileId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(profileId));
    await prefs.remove(_legacyKey(profileId));
  }
}
