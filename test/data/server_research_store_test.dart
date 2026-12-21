import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sol_agent/data/server_research_store.dart';
import 'package:sol_agent/domain_ops/execution/environment_probe_service.dart';

void main() {
  group('ServerResearchStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists facts and reports, builds prompt context', () async {
      final store = ServerResearchStore();
      const profileId = 'profile-1';

      final facts = EnvironmentFacts(
        sections: const {
          'OS': 'NAME="Ubuntu"',
          'PORTS': 'LISTEN 0 128 0.0.0.0:22',
        },
        collectedAt: DateTime.utc(2026, 12, 18, 10),
      );

      await store.saveFacts(profileId, facts);
      await store.saveReport(
        profileId,
        mode: 'research',
        text: 'Server is healthy. Docker installed.',
      );
      await store.saveReport(
        profileId,
        mode: 'diagnostics',
        text: 'Port 5060 is not listening.',
      );

      // Новый экземпляр хранилища читает те же данные (персистентность).
      final reloaded = await ServerResearchStore().load(profileId);
      expect(reloaded.hasFacts, isTrue);
      expect(reloaded.factsSections['OS'], contains('Ubuntu'));
      expect(reloaded.researchReport, contains('Docker installed'));
      expect(reloaded.diagnosticsReport, contains('5060'));

      final ctx = await store.buildPromptContext(profileId);
      expect(ctx, contains('<environment_facts'));
      expect(ctx, contains('NAME="Ubuntu"'));
      expect(ctx, contains('<last_research_report'));
      expect(ctx, contains('Docker installed'));
      expect(ctx, contains('<last_diagnostics_report'));
      expect(ctx, contains('Port 5060'));
    });

    test('clear removes stored snapshot', () async {
      final store = ServerResearchStore();
      const profileId = 'profile-2';

      await store.saveFacts(
        profileId,
        EnvironmentFacts(
          sections: const {'OS': 'Ubuntu'},
          collectedAt: DateTime.now(),
        ),
      );
      expect((await store.load(profileId)).hasFacts, isTrue);

      await store.clear(profileId);
      expect((await store.load(profileId)).isEmpty, isTrue);
    });

    test('empty store builds empty prompt context', () async {
      final store = ServerResearchStore();
      final ctx = await store.buildPromptContext('missing-profile');
      expect(ctx, isEmpty);
    });

    test('marks stale vs fresh facts in prompt context', () async {
      final store = ServerResearchStore();
      const profileId = 'profile-stale';
      final now = DateTime.now();
      const ttl = Duration(minutes: 5);

      await store.saveFacts(
        profileId,
        EnvironmentFacts(
          sections: const {'OS': 'Ubuntu'},
          collectedAt: now.subtract(const Duration(hours: 1)),
        ),
      );
      var snapshot = await store.load(profileId);
      expect(snapshot.isFactsStale(ttl: ttl, now: now), isTrue);

      var ctx = ServerResearchStore.snapshotToPromptContext(
        snapshot,
        stalenessTtl: ttl,
        now: now,
      );
      expect(ctx, contains('stale="true"'));

      await store.saveFacts(
        profileId,
        EnvironmentFacts(
          sections: const {'OS': 'Ubuntu'},
          collectedAt: now,
        ),
      );
      snapshot = await store.load(profileId);
      expect(snapshot.isFactsStale(ttl: ttl, now: now), isFalse);

      ctx = ServerResearchStore.snapshotToPromptContext(
        snapshot,
        stalenessTtl: ttl,
        now: now,
      );
      expect(ctx, contains('stale="false"'));
    });
  });
}
