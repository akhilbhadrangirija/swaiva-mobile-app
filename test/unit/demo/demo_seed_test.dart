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
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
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
    await DemoSeed.seedBoth(db: db, vault: vault, now: now);
  });
  tearDown(() {
    db.dispose();
    dir.deleteSync(recursive: true);
  });

  test('creates the parent profile and 3 reports for each profile', () {
    expect(db.getProfile(ProfileIds.parent)!.displayName, DemoSeed.parentName);
    expect(db.getAllDocuments(profileId: 1), hasLength(3));
    expect(db.getAllDocuments(profileId: 2), hasLength(3));
  });

  test("parent's fasting glucose series is 95, 104, 110 (oldest first)", () {
    final series =
        db.getObservationsByCanonicalCode('GLUCOSE_FASTING', profileId: 2);
    expect(series.map((o) => o.valueNumeric), [95, 104, 110]);
    expect(series.map((o) => o.abnormalFlag),
        [AbnormalFlag.normal, AbnormalFlag.high, AbnormalFlag.high]);
    // Dated relative to "now" so trends and 6-month briefs have data.
    final last = DateTime.fromMillisecondsSinceEpoch(series.last.observedAt);
    expect(now.difference(last).inDays, 60);
  });

  test("the user's own series is different and never includes 110", () {
    final mine =
        db.getObservationsByCanonicalCode('GLUCOSE_FASTING', profileId: 1);
    expect(mine.map((o) => o.valueNumeric), [88, 91, 86]);
  });

  test('all demo data is fictional (no real lab names)', () {
    const real = ['lal', 'apollo', 'srl', 'thyrocare', 'metropolis', 'max'];
    for (final p in [1, 2]) {
      for (final d in db.getAllDocuments(profileId: p)) {
        final text = '${d.title} ${d.providerName}'.toLowerCase();
        for (final r in real) {
          expect(RegExp('\\b$r\\b').hasMatch(text), isFalse, reason: text);
        }
      }
    }
  });

  test('report text is searchable per profile', () {
    expect(db.searchReportText('fatty liver', profileId: 2), hasLength(1));
    expect(db.searchReportText('fatty liver', profileId: 1), isEmpty);
    expect(db.searchReportText('vitamin', profileId: 1), isNotEmpty);
  });

  test('documents are encrypted PDFs in the vault', () async {
    final doc = db.getAllDocuments(profileId: 2).first;
    final raw = File('${dir.path}/${doc.encryptedFilePath}').readAsBytesSync();
    expect(String.fromCharCodes(raw.take(5)), isNot('%PDF-'));
    final plain = await vault.readAndDecrypt(relativePath: doc.encryptedFilePath);
    expect(String.fromCharCodes(plain.take(5)), '%PDF-');
  });

  test('seeding again changes nothing', () async {
    await DemoSeed.seedBoth(db: db, vault: vault, now: now);
    expect(db.getAllDocuments(profileId: 1), hasLength(3));
    expect(db.getAllDocuments(profileId: 2), hasLength(3));
    expect(db.getProfiles(), hasLength(2));
  });

  test('repository seedDemoData delegates to the two-profile seed', () async {
    final fresh = AppDatabase.openInMemory();
    addTearDown(fresh.dispose);
    await DocumentVaultRepository(db: fresh, vault: vault, profileId: 1)
        .seedDemoData();
    expect(fresh.getAllDocuments(profileId: 2), hasLength(3));
  });

  test("on demo data, the user's answers never show the parent's 110", () async {
    final dict = BiomarkerDictionary(const []);
    final mine = await GroundedQaService(db: db, dictionary: dict, profileId: 1)
        .answerQuestion('fasting glucose');
    expect(mine.educationalExplanation, isNot(contains('110')));
    expect(mine.sourceFacts.map((f) => f.statement).join(' '),
        isNot(contains('110')));
  });

  test("the parent's visit brief flags the rising glucose", () {
    final brief = VisitBriefService(db: db, profileId: 2)
        .buildBrief(timeframe: BriefTimeframe.last1Year);
    final codes = [
      ...brief.abnormalTrends.map((t) => t.canonicalCode),
      ...brief.abnormalObservations.map((o) => o.canonicalCode),
    ];
    expect(codes, contains('GLUCOSE_FASTING'));
    final mine = VisitBriefService(db: db, profileId: 1)
        .buildBrief(timeframe: BriefTimeframe.last1Year);
    expect(mine.medications.map((m) => m.drugNameRaw),
        isNot(contains(startsWith('Metformin'))));
  });
}
