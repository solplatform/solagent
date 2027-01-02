import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/features/installer/models/installer_parameter.dart';
import 'package:sol_agent/features/installer/services/installer_parameter_service.dart';
import 'package:sol_agent/l10n/app_localizations.dart';

void main() {
  group('InstallerParameterService', () {
    testWidgets('public-ip defaults to identity domain without second prompt',
        (tester) async {
      // Create a MaterialApp to get a localization context
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              InstallerParameterService.setLocalizationContext(ctx);
              return const Scaffold(body: Text('test'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final requested = <String>[];
      final service = InstallerParameterService(
        requester: (request) async {
          requested.add(request.name);
          if (request.name == 'domain') return 'sip.solplatform.pro';
          return null;
        },
      );

      await service.ensureDomain();
      final resolved = await service.resolve(
        'aliases=<domain> <public-ip> localhost',
      );

      expect(resolved,
          'aliases=sip.solplatform.pro sip.solplatform.pro localhost');
      expect(requested, ['domain']);
      expect(service.values['public-ip'], 'sip.solplatform.pro');
    });

    testWidgets('sip-domain/admin-host aliases use cached domain without prompt',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              InstallerParameterService.setLocalizationContext(ctx);
              return const Scaffold(body: Text('test'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final requested = <String>[];
      final service = InstallerParameterService(
        requester: (request) async {
          requested.add(request.name);
          if (request.name == 'domain') return 'sip.solplatform.pro';
          return null;
        },
      );

      await service.ensureDomain();
      final resolved = await service.resolve(
        'https://<admin-host>:8092/health <sip-domain>',
      );

      expect(
        resolved,
        'https://sip.solplatform.pro:8092/health sip.solplatform.pro',
      );
      expect(requested, ['domain']);
    });

    testWidgets('public-ip is still asked when domain is unknown',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              InstallerParameterService.setLocalizationContext(ctx);
              return const Scaffold(body: Text('test'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final requested = <String>[];
      final service = InstallerParameterService(
        requester: (request) async {
          requested.add(request.name);
          if (request.name == 'public-ip') return '203.0.113.10';
          return null;
        },
      );

      final resolved = await service.resolve('<public-ip>');
      expect(resolved, '203.0.113.10');
      expect(requested, ['public-ip']);
      expect(InstallerParameterCatalog.isValidAddress('public-ip', resolved),
          isTrue);
    });

    testWidgets('values survive screen/controller recreation (same profileId)',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              InstallerParameterService.setLocalizationContext(ctx);
              return const Scaffold(body: Text('test'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final firstAsked = <String>[];
      final first = InstallerParameterService(
        profileId: 'profile-session-cache-test',
        requester: (request) async {
          firstAsked.add(request.name);
          if (request.name == 'domain') return 'sip.example.com';
          if (request.name == 'flexisip-password') return 'secret';
          return null;
        },
      );
      await first.resolve('<domain> <flexisip-password>');
      expect(firstAsked, ['domain', 'flexisip-password']);

      final secondAsked = <String>[];
      final second = InstallerParameterService(
        profileId: 'profile-session-cache-test',
        requester: (request) async {
          secondAsked.add(request.name);
          return null;
        },
      );
      final resolved = await second.resolve('<domain> <flexisip-password>');
      expect(resolved, 'sip.example.com secret');
      expect(secondAsked, isEmpty);

      await second.clear();
      final thirdAsked = <String>[];
      final third = InstallerParameterService(
        profileId: 'profile-session-cache-test',
        requester: (request) async {
          thirdAsked.add(request.name);
          if (request.name == 'domain') return 'other.example.com';
          return null;
        },
      );
      expect(await third.resolve('<domain>'), 'other.example.com');
      expect(thirdAsked, ['domain']);
    });
  });
}
