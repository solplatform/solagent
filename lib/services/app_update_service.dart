import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Результат проверки обновления приложения.
enum AppUpdateStatus {
  /// Проверка выключена/не настроена.
  disabled,

  /// Приложение установлено из Google Play / RuStore — обновлениями управляет магазин.
  storeManaged,

  /// Проверка уже выполнялась менее 12 часов назад.
  tooSoon,

  /// Установленная версия не старше опубликованной.
  upToDate,

  /// Пользователь попросил не напоминать об этой версии.
  dismissed,

  /// Есть новая версия.
  updateAvailable,

  /// Не удалось проверить (сеть, парсинг ответа и т.п.).
  failed,
}

class AppUpdateResult {
  final AppUpdateStatus status;
  final String? latestVersion;
  final String? currentVersion;
  final String? releaseUrl;
  final String? error;

  const AppUpdateResult({
    required this.status,
    this.latestVersion,
    this.currentVersion,
    this.releaseUrl,
    this.error,
  });

  bool get hasUpdate => status == AppUpdateStatus.updateAvailable;

  factory AppUpdateResult.failed(String error, {String? currentVersion}) =>
      AppUpdateResult(
        status: AppUpdateStatus.failed,
        error: error,
        currentVersion: currentVersion,
      );
}

/// SemVer для сравнения версий (major.minor.patch), как в SolSIP.
class AppSemVer {
  final int major;
  final int minor;
  final int patch;

  const AppSemVer(this.major, this.minor, this.patch);

  static AppSemVer? parse(String value) {
    final match =
        RegExp(r'(?:v|V)?(\d+)\.(\d+)\.(\d+)').firstMatch(value.trim());
    if (match == null) return null;
    return AppSemVer(
      int.tryParse(match.group(1)!) ?? 0,
      int.tryParse(match.group(2)!) ?? 0,
      int.tryParse(match.group(3)!) ?? 0,
    );
  }

  int compareTo(AppSemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';
}

/// Проверка обновлений SolAgent по последнему GitHub Release.
///
/// - если приложение установлено из Google Play / RuStore (`installerStore`), проверка
///   пропускается: обновлениями управляет магазин;
/// - в фоне/при старте не чаще одного раза в 12 часов (force=true для ручной проверки);
/// - сравнивает SemVer установленной версии с `tag_name` последнего релиза;
/// - запоминает пропущенную пользователем версию;
/// - ссылка на скачивание — `https://github.com/solplatform/solagent/releases/latest`.
class AppUpdateService {
  static const String repo = String.fromEnvironment(
    'SOLAGENT_UPDATE_REPO',
    defaultValue: 'solplatform/solagent',
  );
  static const Duration checkInterval = Duration(hours: 12);
  static const Set<String> storeInstallers = {
    'com.android.vending', // Google Play
    'com.google.android.feedback',
    'ru.rustore', // RuStore
    'ru.rustore.sdk',
  };

  static const String _prefsLastCheck = 'app_update_last_check_ms';
  static const String _prefsLastVersion = 'app_update_last_version';
  static const String _prefsLastInstallTime = 'app_update_last_install_time';
  static const String _prefsDismissedVersion = 'app_update_dismissed_version';

  static String get latestReleaseUrl =>
      'https://github.com/$repo/releases/latest';
  static String get latestReleaseApiUrl =>
      'https://api.github.com/repos/$repo/releases/latest';

  final Dio _dio;
  final Future<PackageInfo> Function() _packageInfoLoader;
  final Future<SharedPreferences> Function() _prefsLoader;

  AppUpdateService({
    Dio? dio,
    Future<PackageInfo> Function()? packageInfoLoader,
    Future<SharedPreferences> Function()? prefsLoader,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
                sendTimeout: const Duration(seconds: 10),
              ),
            ),
        _packageInfoLoader = packageInfoLoader ?? PackageInfo.fromPlatform,
        _prefsLoader = prefsLoader ?? SharedPreferences.getInstance;

  static final AppUpdateService instance = AppUpdateService();

  static bool isStoreInstaller(String? installer) =>
      installer != null && storeInstallers.contains(installer.trim());

  /// Проверить обновление. [force] — ручная проверка (игнорирует 12-часовой
  /// интервал и пропуск версии, но не магазинный источник установки).
  Future<AppUpdateResult> check({bool force = false}) async {
    final PackageInfo info;
    try {
      info = await _packageInfoLoader();
    } catch (e) {
      return AppUpdateResult.failed('package info: $e');
    }
    final currentVersion = info.version.trim();
    if (isStoreInstaller(info.installerStore)) {
      debugPrint(
        '[AppUpdate] installed from store (${info.installerStore}), skipping',
      );
      return AppUpdateResult(
        status: AppUpdateStatus.storeManaged,
        currentVersion: currentVersion,
      );
    }

    SharedPreferences prefs;
    try {
      prefs = await _prefsLoader();
    } catch (e) {
      return AppUpdateResult.failed(
        'preferences: $e',
        currentVersion: currentVersion,
      );
    }
    if (!force && !shouldCheckNow(prefs, info)) {
      debugPrint('[AppUpdate] checked less than 12h ago, skipping');
      return AppUpdateResult(
        status: AppUpdateStatus.tooSoon,
        currentVersion: currentVersion,
      );
    }

    final String tag;
    try {
      tag = await _fetchLatestTag(currentVersion);
    } catch (e) {
      debugPrint('[AppUpdate] GitHub check failed: $e');
      return AppUpdateResult.failed(
        e.toString(),
        currentVersion: currentVersion,
      );
    }

    final latestSem = AppSemVer.parse(tag);
    final currentSem = AppSemVer.parse(currentVersion);
    if (latestSem == null || currentSem == null) {
      return AppUpdateResult.failed(
        'bad version: latest=$tag current=$currentVersion',
        currentVersion: currentVersion,
      );
    }
    await rememberCheck(prefs, info);

    if (latestSem.compareTo(currentSem) <= 0) {
      return AppUpdateResult(
        status: AppUpdateStatus.upToDate,
        latestVersion: tag,
        currentVersion: currentVersion,
      );
    }
    final dismissed = prefs.getString(_prefsDismissedVersion) ?? '';
    if (!force && dismissed == tag) {
      return AppUpdateResult(
        status: AppUpdateStatus.dismissed,
        latestVersion: tag,
        currentVersion: currentVersion,
      );
    }
    return AppUpdateResult(
      status: AppUpdateStatus.updateAvailable,
      latestVersion: tag,
      currentVersion: currentVersion,
      releaseUrl: latestReleaseUrl,
    );
  }

  static bool shouldCheckNow(SharedPreferences prefs, PackageInfo info) {
    if (prefs.getString(_prefsLastVersion) != info.version) return true;
    final installTime =
        (info.installTime ?? info.updateTime)?.millisecondsSinceEpoch;
    if (installTime != null &&
        prefs.getInt(_prefsLastInstallTime) != installTime) {
      return true;
    }
    final last = prefs.getInt(_prefsLastCheck) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    return now - last >= checkInterval.inMilliseconds;
  }

  static Future<void> rememberCheck(
    SharedPreferences prefs,
    PackageInfo info,
  ) async {
    await prefs.setInt(_prefsLastCheck, DateTime.now().millisecondsSinceEpoch);
    await prefs.setString(_prefsLastVersion, info.version);
    final installTime =
        (info.installTime ?? info.updateTime)?.millisecondsSinceEpoch;
    if (installTime != null) {
      await prefs.setInt(_prefsLastInstallTime, installTime);
    }
  }

  Future<void> dismiss(String version) async {
    final prefs = await _prefsLoader();
    await prefs.setString(_prefsDismissedVersion, version);
    debugPrint('[AppUpdate] dismissed version $version');
  }

  Future<String?> dismissedVersion() async {
    final prefs = await _prefsLoader();
    final value = prefs.getString(_prefsDismissedVersion);
    return value == null || value.isEmpty ? null : value;
  }

  Future<String> _fetchLatestTag(String currentVersion) async {
    final response = await _dio.get<dynamic>(
      latestReleaseApiUrl,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: true,
        headers: {
          'Accept': 'application/vnd.github.v3+json',
          'User-Agent': 'SolAgent/$currentVersion',
          'Cache-Control': 'no-cache',
        },
      ),
    );
    final raw = response.data?.toString() ?? '';
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('unexpected GitHub release response');
    }
    final tag = (decoded['tag_name'] as String?)?.trim() ?? '';
    if (tag.isEmpty) {
      throw const FormatException('GitHub release has no tag_name');
    }
    return tag;
  }
}
