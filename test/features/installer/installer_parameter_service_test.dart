import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/features/installer/models/installer_parameter.dart';
import 'package:sol_agent/features/installer/services/installer_parameter_service.dart';

void main() {
  group('InstallerParameterService', () {
    test('public-ip defaults to identity domain without second prompt',
        () async {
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

    test('sip-domain/admin-host aliases use cached domain without prompt',
        () async {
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

    test('public-ip is still asked when domain is unknown', () async {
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
  });
}
