import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sol_agent/services/app_update_service.dart';

PackageInfo _info({
  String version = '1.0.2',
  String? installerStore,
}) {
  return PackageInfo(
    appName: 'SolAgent',
    packageName: 'pro.solplatform.sol_agent',
    version: version,
    buildNumber: '3',
    installerStore: installerStore,
  );
}

Dio _dioWithRelease(String tagName) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: '{"tag_name":"$tagName","name":"release"}',
          ),
        );
      },
    ),
  );
  return dio;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AppSemVer parses v-prefixed versions and compares', () {
    final a = AppSemVer.parse('1.0.2')!;
    final b = AppSemVer.parse('v1.0.3')!;
    expect(b.compareTo(a), greaterThan(0));
    expect(a.compareTo(AppSemVer.parse('1.0.2')!), 0);
    expect(AppSemVer.parse('nope'), isNull);
  });

  test('store installers are detected', () {
    expect(AppUpdateService.isStoreInstaller('com.android.vending'), isTrue);
    expect(AppUpdateService.isStoreInstaller('ru.rustore'), isTrue);
    expect(AppUpdateService.isStoreInstaller('ru.rustore.sdk'), isTrue);
    expect(AppUpdateService.isStoreInstaller('com.example.installer'), isFalse);
    expect(AppUpdateService.isStoreInstaller(null), isFalse);
  });

  test('store-installed app skips update check', () async {
    final service = AppUpdateService(
      dio: _dioWithRelease('v9.9.9'),
      packageInfoLoader: () async =>
          _info(installerStore: 'com.android.vending'),
    );
    final result = await service.check(force: true);
    expect(result.status, AppUpdateStatus.storeManaged);
  });

  test('newer GitHub tag returns updateAvailable and throttle works', () async {
    final service = AppUpdateService(
      dio: _dioWithRelease('v1.0.3'),
      packageInfoLoader: () async => _info(version: '1.0.2'),
    );
    final result = await service.check();
    expect(result.status, AppUpdateStatus.updateAvailable);
    expect(result.latestVersion, 'v1.0.3');
    expect(result.currentVersion, '1.0.2');
    expect(result.releaseUrl, contains('solplatform/solagent/releases/latest'));

    final again = await service.check();
    expect(again.status, AppUpdateStatus.tooSoon);
  });

  test('same version is upToDate', () async {
    final service = AppUpdateService(
      dio: _dioWithRelease('v1.0.2'),
      packageInfoLoader: () async => _info(version: '1.0.2'),
    );
    final result = await service.check();
    expect(result.status, AppUpdateStatus.upToDate);
  });

  test('dismissed version is not offered until force', () async {
    final service = AppUpdateService(
      dio: _dioWithRelease('v1.0.3'),
      packageInfoLoader: () async => _info(version: '1.0.2'),
    );
    await service.dismiss('v1.0.3');
    final result = await service.check();
    expect(result.status, AppUpdateStatus.dismissed);
    final forced = await service.check(force: true);
    expect(forced.status, AppUpdateStatus.updateAvailable);
  });
}
