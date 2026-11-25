import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/provenance_viewer/presentation/provenance_viewer_screen.dart';
import 'package:swaiva_app/features/vault/data/document_vault_repository.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

class _PdfVault extends DocumentVaultRepository {
  _PdfVault({required super.db, required super.vault}) : super(profileId: 1);
  @override
  Future<List<int>> getDecryptedDocumentBytes(String docId) async =>
      utf8.encode('%PDF-1.4');
}

void main() {
  testWidgets(
    'opened from a source: that row is selected, chips show test names, '
    'no stray box on the rebuilt page',
    (tester) async {
      final db = AppDatabase.openInMemory();
      addTearDown(db.dispose);
      db.insertDocument(
        DocumentEntry(
          id: 'd1',
          title: 'Northwind Diagnostics · Lipid and vitamin check',
          docType: DocType.labReport,
          encryptedFilePath: 'x.enc',
          mimeType: 'application/pdf',
          providerName: 'Northwind Diagnostics',
          reportDate: DateTime(2026, 10, 25).millisecondsSinceEpoch,
          importedAt: DateTime(2026, 10, 25).millisecondsSinceEpoch,
          processingStatus: ProcessingStatus.verified,
        ),
        profileId: 1,
      );
      ObservationEntry obs(String id, String code, String name, String v) =>
          ObservationEntry(
            id: id,
            docId: 'd1',
            canonicalCode: code,
            rawTestName: name,
            valueNumeric: double.parse(v),
            valueText: v,
            unit: 'mg/dL',
            refRangeRaw: '< 200',
            abnormalFlag: AbnormalFlag.normal,
            observedAt: DateTime(2026, 10, 25).millisecondsSinceEpoch,
            pageNum: 1,
            bboxJson: jsonEncode([0.1, 0.9, 0.9, 0.95]),
            confidence: 0.98,
            isUserVerified: true,
          );
      db.insertObservations([
        obs('g', 'GLU_FASTING', 'Fasting Glucose', '86'),
        obs('c', 'CHOL_TOTAL', 'Total Cholesterol', '189'),
      ], profileId: 1);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            documentVaultRepositoryProvider.overrideWithValue(
              _PdfVault(
                db: db,
                vault: EncryptedVault(keystoreProvider: KeystoreProvider()),
              ),
            ),
          ],
          child: const MaterialApp(
            home: ProvenanceViewerScreen(
              documentId: 'd1',
              highlightBbox: [0.1, 0.9, 0.9, 0.95],
              observationId: 'c',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Exactly the tapped result is marked on the page.
      final marked = find.byKey(const Key('provenance-highlight-box'));
      expect(marked, findsOneWidget);
      expect(
        find.descendant(of: marked, matching: find.text('189')),
        findsOneWidget,
      );
      // Chips name the test, not the internal code.
      expect(find.text('Total Cholesterol 189 mg/dL · p1'), findsOneWidget);
      expect(find.textContaining('CHOL_TOTAL'), findsNothing);
      // No overlay drawn from stored positions on the rebuilt page.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color ==
                  const Color(0x336FB1FF),
        ),
        findsNothing,
      );
    },
  );
}
