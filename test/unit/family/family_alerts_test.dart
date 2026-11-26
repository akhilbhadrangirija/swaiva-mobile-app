import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/demo/demo_seed.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';
import 'package:swaiva_app/features/family/data/family_local_store.dart';
import 'package:swaiva_app/features/family/domain/alert_builder.dart';
import 'package:swaiva_app/features/family/domain/alert_service.dart';
import 'package:swaiva_app/features/family/domain/family_alert.dart';
import 'package:swaiva_app/features/family/domain/pairing_service.dart';

import '../../helpers/family_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dict = BiomarkerDictionary([
    BiomarkerDefinition(
      code: 'GLUCOSE_FASTING',
      name: 'Fasting Glucose',
      category: 'Glycemic Control',
      description: '',
      canonicalUnit: 'mg/dL',
      refLow: 70,
      refHigh: 100,
      aliases: ['fasting glucose'],
    ),
  ]);
  const on = StaticCloudConfigSource(
    CloudConfig(pairingEnabled: true, alertsEnabled: true),
  );

  ObservationEntry obs(String name, String value, String range) {
    final v = double.tryParse(value);
    final (lo, hi) = (
      range.startsWith('<') ? null : double.tryParse(range.split('-').first),
      double.tryParse(range.replaceAll('<', '').split('-').last.trim()),
    );
    return ObservationEntry(
      id: name,
      docId: 'd',
      canonicalCode: name == 'Fasting Glucose' ? 'GLUCOSE_FASTING' : 'X',
      rawTestName: name,
      valueNumeric: v,
      valueText: value,
      refRangeLow: range.isEmpty ? null : lo,
      refRangeHigh: range.isEmpty ? null : hi,
      refRangeRaw: range.isEmpty ? null : range,
      abnormalFlag: AbnormalFlag.unknown,
      observedAt: 0,
      pageNum: 1,
      bboxJson: '[]',
      confidence: 1,
      isUserVerified: true,
    );
  }

  final doc = DocumentEntry(
    id: 'd',
    title: 'Riverside Clinical Lab · Follow-up panel',
    docType: DocType.labReport,
    encryptedFilePath: 'x',
    mimeType: 'application/pdf',
    reportDate: DateTime(2026, 11, 24).millisecondsSinceEpoch,
    importedAt: 0,
    processingStatus: ProcessingStatus.verified,
  );

  group('AlertBuilder', () {
    test('names the test and above/below; never values, title or lab', () {
      final c = AlertBuilder.build(
        doc: doc,
        dictionary: dict,
        now: DateTime(2026, 11, 24, 12),
        rows: [
          obs('Fasting Glucose', '110', '70-100'),
          obs('Vitamin D', '18', '30-100'),
          obs('Creatinine', '1.0', '0.6-1.1'),
          obs('Ferritin', '900', ''), // no printed range: skipped
        ],
      )!;
      expect(c.items, const [
        AlertItem('Fasting Glucose', AlertDirection.above),
        AlertItem('Vitamin D', AlertDirection.below),
      ]);
      expect(c.reportLabel, 'lab report');
      expect(c.relativeDate, 'today');
      final all = '${c.reportLabel} ${c.relativeDate} ${c.items}';
      for (final v in ['110', '18', '900', 'Riverside', '2026']) {
        expect(all, isNot(contains(v)));
      }
    });

    test('nothing out of range -> no alert', () {
      expect(
        AlertBuilder.build(
          doc: doc,
          dictionary: dict,
          rows: [obs('Creatinine', '1.0', '0.6-1.1')],
        ),
        isNull,
      );
    });

    test('test names that carry a name or digits are dropped', () {
      final c = AlertBuilder.build(
        doc: doc,
        dictionary: dict,
        knownNames: const ['Alex Mathew'],
        rows: [
          obs('Glucose (ref by Dr Rao)', '150', '70-100'),
          obs('Sample 98765 glucose', '150', '70-100'),
          obs('Alex Mathew glucose', '150', '70-100'),
          obs('Total Cholesterol', '224', '< 200'),
        ],
      )!;
      expect(c.items.map((i) => i.test), ['Total Cholesterol']);
    });

    test('at most 10 items', () {
      final c = AlertBuilder.build(
        doc: doc,
        dictionary: dict,
        rows: [for (var i = 0; i < 15; i++) obs('Test ${'abcdefghijklmno'[i]}', '5', '1-2')],
      )!;
      expect(c.items, hasLength(10));
    });
  });

  group('AlertService (owner A -> family member B)', () {
    late FakeFamilyCloud cloud;
    late AppDatabase dbA, dbB;
    late FakeFamilyBackend backendA, backendB;
    late FamilyLocalStore storeA, storeB;
    late ConsentRepository consentsA;
    late Directory vaultDir;
    late EncryptedVault vault;

    AlertService service({
      required AppDatabase db,
      required FakeFamilyBackend backend,
      required FamilyLocalStore store,
      required ConsentRepository consents,
      CloudConfigSource config = on,
    }) => AlertService(
      db: db,
      backend: backend,
      store: store,
      consents: consents,
      config: config,
      dictionary: dict,
      now: () => DateTime.now(),
    );

    setUp(() async {
      cloud = FakeFamilyCloud()..now = DateTime.now();
      dbA = AppDatabase.openInMemory();
      dbB = AppDatabase.openInMemory();
      dbA.renameProfile(1, 'Alex Mathew');
      backendA = FakeFamilyBackend(cloud, 'uid-A');
      backendB = FakeFamilyBackend(cloud, 'uid-B');
      storeA = FamilyLocalStore(dbA);
      storeB = FamilyLocalStore(dbB);
      consentsA = ConsentRepository(dbA);
      vaultDir = Directory.systemTemp.createTempSync('family_');
      vault = EncryptedVault(
        keystoreProvider: KeystoreProvider(),
        customVaultDir: vaultDir.path,
      );
      final invite = await PairingService(backendA, storeA).createInvite();
      await PairingService(backendB, storeB).join(invite.qrData);
      await PairingService(backendA, storeA)
          .completeAsInviter(cloud.pairs.values.single);
      storeB.setPeerName('Amma');
    });
    tearDown(() {
      dbA.dispose();
      dbB.dispose();
      vaultDir.deleteSync(recursive: true);
    });

    /// Phone A saves the demo report (fasting glucose 110 mg/dL) after review.
    Future<String> saveDemoReport() async {
      final (d, drafts) = await DemoSeed.stageAlertReport(db: dbA, vault: vault);
      DraftSaver(db: dbA, dictionary: dict).save(
        profileId: 1,
        docId: d.id,
        drafts: drafts,
        observedAt: d.reportDate!,
      );
      return d.id;
    }

    test('sharing on: one alert with no values or names; push target set',
        () async {
      consentsA.grant(1, ConsentPurpose.shareAlerts);
      final out = await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
      ).onReportSaved(await saveDemoReport());

      expect(out.sent, isTrue);
      final alert = cloud.alerts.values.single;
      expect(alert['from'], 'uid-A');
      expect(alert['to'], 'uid-B');
      expect(alert['items'], [
        {'test': 'Fasting Glucose', 'direction': 'above'},
        {'test': 'HbA1c', 'direction': 'above'},
        {'test': 'Total Cholesterol', 'direction': 'above'},
      ]);
      // Timestamps (expireAt) are left out: their milliseconds can read "110".
      final text = {
        for (final e in alert.entries)
          if (e.value is! DateTime) e.key: e.value,
      }.toString();
      for (final forbidden in [
        '110', '6.3', '224', 'Alex', 'Amma', 'Riverside', 'mg/dL',
      ]) {
        expect(text, isNot(contains(forbidden)), reason: forbidden);
      }
      expect(
        (alert['expireAt']! as DateTime).difference(DateTime.now()).inDays,
        inInclusiveRange(6, 7),
      );

      // send_log: purpose share_alerts, counts only.
      final log = dbA.getSendLog(profileId: 1).single;
      expect(log.purpose, ConsentPurpose.shareAlerts);
      expect(log.provider, 'firebase');
      expect(log.factCount, 3);
      expect(log.charsSent, greaterThan(0));
    });

    test('sharing off (the default): nothing is written', () async {
      final out = await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
      ).onReportSaved(await saveDemoReport());
      expect(out.skipped, AlertSkip.sharingOff);
      expect(cloud.alerts, isEmpty);
      expect(dbA.getSendLog(profileId: 1), isEmpty);

      consentsA.grant(1, ConsentPurpose.shareAlerts);
      consentsA.revoke(1, ConsentPurpose.shareAlerts);
      await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
      ).onReportSaved(await saveDemoReport());
      expect(cloud.alerts, isEmpty, reason: 'switching off stops at once');
    });

    test('Remote Config alerts_enabled off, or not paired: nothing written',
        () async {
      consentsA.grant(1, ConsentPurpose.shareAlerts);
      final off = await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
        config: const StaticCloudConfigSource(),
      ).onReportSaved(await saveDemoReport());
      expect(off.skipped, AlertSkip.featureOff);

      await PairingService(backendA, storeA).unpair();
      final unpaired = await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
      ).onReportSaved(await saveDemoReport());
      expect(unpaired.skipped, AlertSkip.notPaired);
      expect(cloud.alerts, isEmpty);
    });

    test('B fetches into the inbox, then the alert is gone from Firebase',
        () async {
      consentsA.grant(1, ConsentPurpose.shareAlerts);
      await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
      ).onReportSaved(await saveDemoReport());

      final added = await service(
        db: dbB, backend: backendB, store: storeB,
        consents: ConsentRepository(dbB),
      ).syncInbox();
      expect(added, 1);
      expect(cloud.alerts, isEmpty);

      final entry = storeB.inbox().single;
      expect(entry.items.first, const AlertItem('Fasting Glucose', AlertDirection.above));
      expect(
        AlertService.headline(storeB.pair()!.displayName, entry.items.first),
        "Amma's new report: fasting glucose above the lab's printed range.",
      );
      expect(storeB.unreadCount(), 1);
      storeB.markAllRead();
      expect(storeB.unreadCount(), 0);
    });

    test("A can't read its own sent alerts; B only gets its own", () async {
      consentsA.grant(1, ConsentPurpose.shareAlerts);
      await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
      ).onReportSaved(await saveDemoReport());
      expect(await backendA.fetchAlerts(), isEmpty);
      expect(await backendB.fetchAlerts(), hasLength(1));
    });

    test('unpairing removes alerts still waiting in Firebase', () async {
      consentsA.grant(1, ConsentPurpose.shareAlerts);
      await service(
        db: dbA, backend: backendA, store: storeA, consents: consentsA,
      ).onReportSaved(await saveDemoReport());
      await PairingService(backendB, storeB).unpair();
      expect(cloud.alerts, isEmpty);
    });

    test('testPhrase lowercases plain names only', () {
      expect(AlertService.testPhrase('Fasting Glucose'), 'fasting glucose');
      expect(AlertService.testPhrase('HbA1c'), 'HbA1c');
      expect(AlertService.testPhrase('TSH'), 'TSH');
    });
  });
}
