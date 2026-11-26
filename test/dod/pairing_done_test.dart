import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/consent/data/consent_repository.dart';
import 'package:swaiva_app/features/demo/demo_seed.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';
import 'package:swaiva_app/features/family/data/family_backend.dart';
import 'package:swaiva_app/features/family/data/family_local_store.dart';
import 'package:swaiva_app/features/family/domain/alert_service.dart';
import 'package:swaiva_app/features/family/domain/pairing_service.dart';

import '../helpers/family_fakes.dart';

/// "Done when" of the pairing and family alerts demo plan (phases 1, 3, 4),
/// on the fictional demo data. Phase 5 (two real phones) is the rehearsal.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFamilyCloud cloud;
  late AppDatabase a, b;
  late Directory vaultDir;
  late EncryptedVault vault;
  late PairingService pairA, pairB;
  late ConsentRepository consentsA;

  setUp(() async {
    cloud = FakeFamilyCloud()..now = DateTime.now();
    a = AppDatabase.openInMemory();
    b = AppDatabase.openInMemory();
    vaultDir = Directory.systemTemp.createTempSync('pair_dod_');
    vault = EncryptedVault(
      keystoreProvider: KeystoreProvider(),
      customVaultDir: vaultDir.path,
    );
    await DemoSeed.seedOwner(db: a, vault: vault);
    a.renameProfile(1, 'Arun');
    pairA = PairingService(FakeFamilyBackend(cloud, 'A'), FamilyLocalStore(a));
    pairB = PairingService(FakeFamilyBackend(cloud, 'B'), FamilyLocalStore(b));
    consentsA = ConsentRepository(a);
  });
  tearDown(() {
    a.dispose();
    b.dispose();
    vaultDir.deleteSync(recursive: true);
  });

  AlertService alerts(AppDatabase db, String uid) => AlertService(
    db: db,
    backend: FakeFamilyBackend(cloud, uid),
    store: FamilyLocalStore(db),
    consents: ConsentRepository(db),
    config: const StaticCloudConfigSource(
      CloudConfig(pairingEnabled: true, alertsEnabled: true),
    ),
    dictionary: BiomarkerDictionary(const []),
  );

  Future<String> saveDemoReport() async {
    final (doc, drafts) = await DemoSeed.stageAlertReport(db: a, vault: vault);
    DraftSaver(db: a, dictionary: BiomarkerDictionary(const [])).save(
      profileId: 1,
      docId: doc.id,
      drafts: drafts,
      observedAt: doc.reportDate!,
    );
    return doc.id;
  }

  Future<void> pair() async {
    final invite = await pairA.createInvite();
    await pairB.join(invite.qrData);
    await pairA.completeAsInviter(cloud.pairs[invite.hash]!);
    FamilyLocalStore(b).setPeerName('Amma');
  }

  test('Phase 1: one owner per phone', () {
    expect(a.getProfiles(), hasLength(1));
  });

  test('Phase 3: pair from a fresh invite; no invite left; a used code is '
      'invalid; unpairing on one phone clears both', () async {
    final invite = await pairA.createInvite();
    await pairB.join(invite.qrData);
    expect(cloud.invites, isEmpty);
    await expectLater(pairB.join(invite.qrData), throwsA(isA<Object>()));
    await pairA.completeAsInviter(cloud.pairs[invite.hash]!);
    await pairB.unpair();
    expect(pairA.forgetIfGone(invite.hash), isTrue);
    expect(FamilyLocalStore(a).pair(), isNull);
    expect(FamilyLocalStore(b).pair(), isNull);
  });

  test('Phase 4: saving the 110 mg/dL report on A alerts B; the alert has no '
      'values and no names; gone from Firebase after B opens it', () async {
    await pair();
    consentsA.grant(1, ConsentPurpose.shareAlerts);
    final out = await alerts(a, 'A').onReportSaved(await saveDemoReport());
    expect(out.sent, isTrue);

    // Timestamps (expireAt) are left out: their milliseconds can read "110".
    final doc = {
      for (final e in cloud.alerts.values.single.entries)
        if (e.value is! DateTime) e.key: e.value,
    }.toString();
    for (final v in ['110', '6.3', '224', 'Arun', 'Amma', 'Riverside']) {
      expect(doc, isNot(contains(v)), reason: v);
    }
    expect(await alerts(b, 'B').syncInbox(), 1);
    expect(cloud.alerts, isEmpty);
    final entry = FamilyLocalStore(b).inbox().single;
    expect(
      AlertService.headline('Amma', entry.items.first),
      "Amma's new report: fasting glucose above the lab's printed range.",
    );
  });

  test('Phase 4: with sharing off, nothing is written', () async {
    await pair();
    await alerts(a, 'A').onReportSaved(await saveDemoReport());
    expect(cloud.alerts, isEmpty);
    expect(a.getSendLog(profileId: 1), isEmpty);
  });

  test('UI text never calls alerts encrypted', () {
    final offenders = Directory('lib/features/family')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) => RegExp(r"'[^'\n]*encrypt[^'\n]*'", caseSensitive: false)
              .hasMatch(f.readAsStringSync()),
        )
        .map((f) => f.path)
        .toList();
    expect(offenders, isEmpty);
    expect(RemotePair, isNotNull);
  });
}
