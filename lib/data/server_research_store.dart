import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain_ops/execution/environment_probe_service.dart';

/// Сохранённый снимок исследования сервера (per server profile).
///
/// Хранит детерминированные факты среды ([factsSections]) и последние отчёты
/// LLM по режимам «Исследование среды» / «Диагностика».
class ServerResearchSnapshot {
  /// Срок актуальности фактов/отчётов по умолчанию.
  static const Duration defaultFactsTtl = Duration(minutes: 5);

  final Map<String, String> factsSections;
  final DateTime? factsCollectedAt;
  final String? researchReport;
  final DateTime? researchReportAt;
  final String? diagnosticsReport;
  final DateTime? diagnosticsReportAt;

  const ServerResearchSnapshot({
    this.factsSections = const {},
    this.factsCollectedAt,
    this.researchReport,
    this.researchReportAt,
    this.diagnosticsReport,
    this.diagnosticsReportAt,
  });

  bool get hasFacts =>
      factsSections.isNotEmpty &&
      factsSections.values.any((v) => v.trim().isNotEmpty);

  bool get isEmpty =>
      !hasFacts &&
      (researchReport == null || researchReport!.trim().isEmpty) &&
      (diagnosticsReport == null || diagnosticsReport!.trim().isEmpty);

  EnvironmentFacts? get facts => hasFacts
      ? EnvironmentFacts(
          sections: factsSections,
          collectedAt: factsCollectedAt ?? DateTime.now(),
        )
      : null;

  /// Устарел ли timestamp (null тоже считается устаревшим/неизвестным).
  bool isTimestampStale(
    DateTime? at, {
    Duration ttl = defaultFactsTtl,
    DateTime? now,
  }) {
    if (at == null) return true;
    final current = now ?? DateTime.now();
    final age = current.difference(at);
    return age.isNegative || age > ttl;
  }

  bool isFactsFresh({
    Duration ttl = defaultFactsTtl,
    DateTime? now,
  }) =>
      hasFacts && !isTimestampStale(factsCollectedAt, ttl: ttl, now: now);

  bool isFactsStale({
    Duration ttl = defaultFactsTtl,
    DateTime? now,
  }) =>
      !isFactsFresh(ttl: ttl, now: now);

  ServerResearchSnapshot copyWith({
    Map<String, String>? factsSections,
    DateTime? factsCollectedAt,
    String? researchReport,
    DateTime? researchReportAt,
    String? diagnosticsReport,
    DateTime? diagnosticsReportAt,
  }) {
    return ServerResearchSnapshot(
      factsSections: factsSections ?? this.factsSections,
      factsCollectedAt: factsCollectedAt ?? this.factsCollectedAt,
      researchReport: researchReport ?? this.researchReport,
      researchReportAt: researchReportAt ?? this.researchReportAt,
      diagnosticsReport: diagnosticsReport ?? this.diagnosticsReport,
      diagnosticsReportAt: diagnosticsReportAt ?? this.diagnosticsReportAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'factsSections': factsSections,
        'factsCollectedAt': factsCollectedAt?.toIso8601String(),
        'researchReport': researchReport,
        'researchReportAt': researchReportAt?.toIso8601String(),
        'diagnosticsReport': diagnosticsReport,
        'diagnosticsReportAt': diagnosticsReportAt?.toIso8601String(),
      };

  factory ServerResearchSnapshot.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(Object? value) =>
        value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;

    final sections = <String, String>{};
    final rawSections = json['factsSections'];
    if (rawSections is Map) {
      rawSections.forEach((key, value) {
        if (key != null && value != null) {
          sections[key.toString()] = value.toString();
        }
      });
    }

    return ServerResearchSnapshot(
      factsSections: sections,
      factsCollectedAt: parseDate(json['factsCollectedAt']),
      researchReport: json['researchReport'] as String?,
      researchReportAt: parseDate(json['researchReportAt']),
      diagnosticsReport: json['diagnosticsReport'] as String?,
      diagnosticsReportAt: parseDate(json['diagnosticsReportAt']),
    );
  }
}

/// Постоянное хранилище результатов исследования сервера.
///
/// Ключ — id профиля сервера; данные лежат в SharedPreferences (JSON).
class ServerResearchStore {
  static const _keyPrefix = 'server_research_v1_';

  String _key(String profileId) => '$_keyPrefix$profileId';

  Future<ServerResearchSnapshot> load(String profileId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(profileId));
      if (raw == null || raw.isEmpty) return const ServerResearchSnapshot();
      final data = jsonDecode(raw);
      if (data is Map<String, dynamic>) {
        return ServerResearchSnapshot.fromJson(data);
      }
      return const ServerResearchSnapshot();
    } catch (e) {
      debugPrint('[ResearchStore] load failed: $e');
      return const ServerResearchSnapshot();
    }
  }

  Future<void> _save(String profileId, ServerResearchSnapshot snapshot) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(profileId), jsonEncode(snapshot.toJson()));
    } catch (e) {
      debugPrint('[ResearchStore] save failed: $e');
    }
  }

  /// Сохранить факты среды (детерминированная разведка по SSH).
  Future<ServerResearchSnapshot> saveFacts(
    String profileId,
    EnvironmentFacts facts,
  ) async {
    final current = await load(profileId);
    final updated = current.copyWith(
      factsSections: facts.sections,
      factsCollectedAt: facts.collectedAt,
    );
    await _save(profileId, updated);
    return updated;
  }

  /// Сохранить отчёт LLM по режиму (`research` или `diagnostics`).
  Future<ServerResearchSnapshot> saveReport(
    String profileId, {
    required String mode,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return load(profileId);
    final current = await load(profileId);
    final now = DateTime.now();
    final updated = mode == 'research'
        ? current.copyWith(researchReport: trimmed, researchReportAt: now)
        : mode == 'diagnostics'
            ? current.copyWith(
                diagnosticsReport: trimmed,
                diagnosticsReportAt: now,
              )
            : current;
    await _save(profileId, updated);
    return updated;
  }

  Future<void> clear(String profileId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(profileId));
    } catch (e) {
      debugPrint('[ResearchStore] clear failed: $e');
    }
  }

  /// Собрать текст для добавления в системный промпт / диагностику.
  Future<String> buildPromptContext(
    String profileId, {
    int maxFactsChars = 20000,
    int maxReportChars = 12000,
    Duration stalenessTtl = ServerResearchSnapshot.defaultFactsTtl,
    DateTime? now,
  }) async {
    final snapshot = await load(profileId);
    return snapshotToPromptContext(
      snapshot,
      maxFactsChars: maxFactsChars,
      maxReportChars: maxReportChars,
      stalenessTtl: stalenessTtl,
      now: now,
    );
  }

  /// Сериализовать снимок исследования в текстовый блок для LLM.
  ///
  /// Устаревшие факты/отчёты помечаются `stale="true"`, чтобы модель
  /// перепроверила их инструментами, а не полагалась на старые данные.
  static String snapshotToPromptContext(
    ServerResearchSnapshot snapshot, {
    int maxFactsChars = 20000,
    int maxReportChars = 12000,
    Duration stalenessTtl = ServerResearchSnapshot.defaultFactsTtl,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final parts = <String>[];

    final facts = snapshot.facts;
    if (facts != null) {
      final stale = snapshot.isTimestampStale(
        snapshot.factsCollectedAt,
        ttl: stalenessTtl,
        now: current,
      );
      parts.add(facts.toPromptText(maxLength: maxFactsChars, stale: stale));
    }

    String? trimReport(String? value, int max) {
      final v = value?.trim() ?? '';
      if (v.isEmpty) return null;
      return v.length > max ? '${v.substring(0, max)}\n... [truncated]' : v;
    }

    String stamp(DateTime? date) => date == null
        ? 'unknown'
        : date.toUtc().toIso8601String().split('.').first;

    final research = trimReport(snapshot.researchReport, maxReportChars);
    if (research != null) {
      final stale = snapshot.isTimestampStale(
        snapshot.researchReportAt,
        ttl: stalenessTtl,
        now: current,
      );
      parts.add(
        '<last_research_report updated_at="${stamp(snapshot.researchReportAt)}" '
        'stale="${stale ? 'true' : 'false'}">\n'
        '$research\n</last_research_report>',
      );
    }
    final diagnostics = trimReport(snapshot.diagnosticsReport, maxReportChars);
    if (diagnostics != null) {
      final stale = snapshot.isTimestampStale(
        snapshot.diagnosticsReportAt,
        ttl: stalenessTtl,
        now: current,
      );
      parts.add(
        '<last_diagnostics_report updated_at="${stamp(snapshot.diagnosticsReportAt)}" '
        'stale="${stale ? 'true' : 'false'}">\n'
        '$diagnostics\n</last_diagnostics_report>',
      );
    }
    return parts.join('\n\n');
  }
}
