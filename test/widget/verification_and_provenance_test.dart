import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/extraction/presentation/review_screen.dart';
import 'package:swaiva_app/features/provenance_viewer/presentation/provenance_viewer_screen.dart';
import 'package:swaiva_app/features/vault/data/document_vault_repository.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';

class TestDocumentVaultRepository extends DocumentVaultRepository {
  TestDocumentVaultRepository({
    required super.db,
    required super.vault,
    super.profileId = 1,
  });

  @override
  Future<List<int>> getDecryptedDocumentBytes(String docId) async {
    return utf8.encode('%PDF-1.4 Fake PDF Content');
  }
}

void main() {
  group('Verification & Visual Provenance Tests', () {
    testWidgets(
      'Fact Review: Low OCR confidence observation flags for user review on ReviewScreen',
      (WidgetTester tester) async {
        final testDb = AppDatabase.openInMemory();

        final doc = DocumentEntry(
          id: 'doc-123',
          title: 'Dr Lal PathLabs Blood Test',
          docType: DocType.labReport,
          encryptedFilePath: 'fake.enc',
          pageCount: 1,
          mimeType: 'application/pdf',
          providerName: 'Dr. Lal PathLabs',
          reportDate: DateTime.now().millisecondsSinceEpoch,
          importedAt: DateTime.now().millisecondsSinceEpoch,
          processingStatus: ProcessingStatus.needsReview,
        );
        testDb.insertDocument(doc, profileId: 1);

        final lowConfidenceObs = ObservationEntry(
          id: 'obs-low-conf-1',
          docId: doc.id,
          canonicalCode: 'HBA1C',
          rawTestName: 'HbA1c Glycated',
          valueNumeric: 6.8,
          valueText: '6.8',
          unit: '%',
          refRangeLow: 4.0,
          refRangeHigh: 5.6,
          refRangeRaw: '4.0 - 5.6',
          abnormalFlag: AbnormalFlag.high,
          observedAt: DateTime.now().millisecondsSinceEpoch,
          pageNum: 1,
          bboxJson: jsonEncode([0.1, 0.2, 0.4, 0.25]),
          confidence: 0.40, // Low OCR confidence (< 0.85)
          isUserVerified: false,
        );

        testDb.insertObservations([lowConfidenceObs], profileId: 1);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(testDb),
            ],
            child: MaterialApp(
              home: ReviewScreen(observation: lowConfidenceObs),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verify AppBar displays flagged warning
        expect(find.text('Check value'), findsOneWidget);
        expect(find.text('Check · 40%'), findsOneWidget);

        // 2. Verify the low-confidence chip is shown, with the reason
        // behind the info button
        expect(find.text('Check this value'), findsOneWidget);
        await tester.tap(find.byTooltip('More info'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('did not match the report text'),
          findsOneWidget,
        );
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();

        // 3. Verify Form fields are populated
        expect(find.text('HbA1c Glycated'), findsOneWidget);
        expect(find.text('6.8'), findsWidgets);
        expect(find.text('%'), findsWidgets);
        expect(find.text('4.0 - 5.6'), findsOneWidget);

        // 4. Edit value from 6.8 to 6.5
        final valueFinder = find.widgetWithText(TextField, '6.8');
        expect(valueFinder, findsOneWidget);
        await tester.enterText(valueFinder, '6.5');
        await tester.pumpAndSettle();

        // 5. Tap 'Save to vault'
        final saveButtonFinder = find.widgetWithText(
          SwButton,
          'Save to vault',
        );
        expect(saveButtonFinder, findsOneWidget);
        await tester.tap(saveButtonFinder);
        await tester.pumpAndSettle();

        // 6. Verify observation in DB was updated to isUserVerified=true and confidence=1.0
        final updatedObs = testDb.getObservationsForDocument(doc.id, profileId: 1);
        expect(updatedObs.length, 1);
        expect(updatedObs.first.valueText, '6.5');
        expect(updatedObs.first.valueNumeric, 6.5);
        expect(updatedObs.first.isUserVerified, isTrue);
        expect(updatedObs.first.confidence, 1.0);

        testDb.dispose();
      },
    );

    testWidgets(
      'Fact Review: High confidence observation does NOT show low confidence warning',
      (WidgetTester tester) async {
        final highConfidenceObs = ObservationEntry(
          id: 'obs-high-conf-1',
          docId: 'doc-any',
          canonicalCode: 'HBA1C',
          rawTestName: 'HbA1c Glycated',
          valueNumeric: 5.4,
          valueText: '5.4',
          unit: '%',
          refRangeLow: 4.0,
          refRangeHigh: 5.6,
          refRangeRaw: '4.0 - 5.6',
          abnormalFlag: AbnormalFlag.normal,
          observedAt: DateTime.now().millisecondsSinceEpoch,
          pageNum: 1,
          bboxJson: jsonEncode([0.1, 0.2, 0.4, 0.25]),
          confidence: 0.95, // High confidence (>= 0.85)
          isUserVerified: false,
        );

        final testDb = AppDatabase.openInMemory();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(testDb),
            ],
            child: MaterialApp(
              home: ReviewScreen(observation: highConfidenceObs),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify AppBar shows Confidence: 95%
        expect(find.text('95% match'), findsOneWidget);
        // Verify Warning chip is NOT shown
        expect(find.text('Check this value'), findsNothing);

        testDb.dispose();
      },
    );

    testWidgets(
      'Audit Provenance: ProvenanceViewerScreen renders electric blue highlight box overlay (.pg-hl)',
      (WidgetTester tester) async {
        final testDb = AppDatabase.openInMemory();
        final doc = DocumentEntry(
          id: 'doc-highlight-1',
          title: 'Dr Lal PathLabs Blood Test',
          docType: DocType.labReport,
          encryptedFilePath: 'fake.enc',
          pageCount: 1,
          mimeType: 'application/pdf',
          providerName: 'Dr. Lal PathLabs',
          reportDate: DateTime.now().millisecondsSinceEpoch,
          importedAt: DateTime.now().millisecondsSinceEpoch,
          processingStatus: ProcessingStatus.verified,
        );
        testDb.insertDocument(doc, profileId: 1);

        final obs = ObservationEntry(
          id: 'obs-hl-1',
          docId: doc.id,
          canonicalCode: 'CHOL_TOTAL',
          rawTestName: 'Total Cholesterol',
          valueNumeric: 195.0,
          valueText: '195',
          unit: 'mg/dL',
          refRangeLow: 125.0,
          refRangeHigh: 200.0,
          refRangeRaw: '125 - 200',
          abnormalFlag: AbnormalFlag.normal,
          observedAt: DateTime.now().millisecondsSinceEpoch,
          pageNum: 1,
          bboxJson: jsonEncode([0.1, 0.2, 0.4, 0.25]),
          confidence: 0.98,
          isUserVerified: true,
        );
        testDb.insertObservations([obs], profileId: 1);

        final mockVaultRepo = TestDocumentVaultRepository(
          db: testDb,
          vault: EncryptedVault(keystoreProvider: KeystoreProvider()),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(testDb),
              documentVaultRepositoryProvider.overrideWithValue(mockVaultRepo),
            ],
            child: const MaterialApp(
              home: ProvenanceViewerScreen(
                documentId: 'doc-highlight-1',
                highlightBbox: [0.1, 0.2, 0.4, 0.25],
                testName: 'CHOL_TOTAL',
                testValue: '195',
              ),
            ),
          ),
        );

        // Allow async document loading to complete
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Verify highlight box overlay is rendered
        expect(
          find.byKey(const Key('provenance-highlight-box')),
          findsOneWidget,
        );

        testDb.dispose();
      },
    );
  });
}
