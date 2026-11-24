import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/appointment_prep/domain/visit_brief_service.dart';
import 'package:swaiva_app/features/demo/demo_seed.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';
import 'package:swaiva_app/features/vault/data/document_vault_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Directory dir;
  late EncryptedVault vault;
  final now = DateTime(2026, 11, 23);

  setUp(() async {
    db = AppDatabase.openInMemory();
    dir = Directory.systemTemp.createTempSync('demo_vault_');
    vault = EncryptedVault(
      keystoreProvider: KeystoreProvider(),
      customVaultDir: dir.path,
    );
    await DemoSeed.seedOwner(db: db, vault: vault, now: now);
  });
  tearDown(() {
    db.dispose();
    dir.deleteSync(recursive: true);
  });

  test('one owner: two reports, no second profile', () {
    expect(db.getProfiles().map((p) => p.id), [ProfileIds.self]);
    expect(db.getAllDocuments(profileId: 1), hasLength(2));
  });

  test('seeded fasting glucose is 95, 104; saving the demo report adds 110',
      () async {
    List<double?> series() => db
        .getObservationsByCanonicalCode('GLUCOSE_FASTING', profileId: 1)
        .map((o) => o.valueNumeric)
        .toList();
    expect(series(), [95, 104]);

    final (doc, drafts) =
        await DemoSeed.stageAlertReport(db: db, vault: vault, now: now);
    expect(doc.processingStatus, ProcessingStatus.needsReview);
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
    DraftSaver(db: db, dictionary: dict).save(
      profileId: 1,
      docId: doc.id,
      drafts: drafts,
      observedAt: doc.reportDate!,
    );
    final obs =
        db.getObservationsByCanonicalCode('GLUCOSE_FASTING', profileId: 1);
    expect(obs.map((o) => o.valueNumeric), [95, 104, 110]);
    expect(obs.last.abnormalFlag, AbnormalFlag.high);
    expect(obs.last.refRangeRaw, '70-100');
  });

  test('all demo data is fictional (no real lab names)', () {
    const real = ['lal', 'apollo', 'srl', 'thyrocare', 'metropolis', 'max'];
    for (final p in [1]) {
      for (final d in db.getAllDocuments(profileId: p)) {
        final text = '${d.title} ${d.providerName}'.toLowerCase();
        for (final r in real) {
          expect(RegExp('\\b$r\\b').hasMatch(text), isFalse, reason: text);
        }
      }
    }
  });

  test('report text is searchable', () {
    expect(db.searchReportText('vitamin', profileId: 1), isNotEmpty);
    expect(db.searchReportText('fatty liver', profileId: 1), isEmpty,
        reason: 'only in the demo report, saved on stage');
  });

  test('documents are encrypted PDFs in the vault', () async {
    final doc = db.getAllDocuments(profileId: 1).first;
    final raw = File('${dir.path}/${doc.encryptedFilePath}').readAsBytesSync();
    expect(String.fromCharCodes(raw.take(5)), isNot('%PDF-'));
    final plain = await vault.readAndDecrypt(relativePath: doc.encryptedFilePath);
    expect(String.fromCharCodes(plain.take(5)), '%PDF-');
  });

  test('seeding again changes nothing', () async {
    await DemoSeed.seedOwner(db: db, vault: vault, now: now);
    expect(db.getAllDocuments(profileId: 1), hasLength(2));
    expect(db.getProfiles(), hasLength(1));
  });

  test('repository seedDemoData seeds the owner', () async {
    final fresh = AppDatabase.openInMemory();
    addTearDown(fresh.dispose);
    await DocumentVaultRepository(db: fresh, vault: vault, profileId: 1)
        .seedDemoData();
    expect(fresh.getAllDocuments(profileId: 1), hasLength(2));
  });

  test("the owner's visit brief flags the rising glucose", () {
    final brief = VisitBriefService(db: db, profileId: 1)
        .buildBrief(timeframe: BriefTimeframe.last1Year);
    final codes = [
      ...brief.abnormalTrends.map((t) => t.canonicalCode),
      ...brief.abnormalObservations.map((o) => o.canonicalCode),
    ];
    expect(codes, contains('GLUCOSE_FASTING'));
  });
}
