import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/app.dart';
import 'package:swaiva_app/app/theme/swaiva_colors.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/features/vault/data/document_vault_repository.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

class MockDocumentVaultRepository extends DocumentVaultRepository {
  MockDocumentVaultRepository({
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
  testWidgets('SwaivaApp renders navigation shell, tabs and privacy shield', (
    WidgetTester tester,
  ) async {
    final testDb = AppDatabase.openInMemory();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(testDb)],
        child: const SwaivaApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Title and Privacy Shield Action in AppBar
    expect(find.text('swaiva'), findsOneWidget);
    expect(find.byTooltip('Privacy Center'), findsOneWidget);

    // Verify Bottom Navigation Destinations
    expect(find.text('Timeline'), findsOneWidget);
    expect(find.text('Trends'), findsOneWidget);
    expect(find.text('Ask'), findsOneWidget);

    // Verify initial Timeline empty state
    expect(find.text('Your Health Timeline is Clean'), findsOneWidget);

    // Verify FAB (+) exists and opens Add a Record bottom sheet
    expect(find.byIcon(Icons.add), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    // Verify Modal Bottom Sheet contains Scan document and Import PDF/image options
    expect(find.text('Add a record'), findsOneWidget);
    expect(find.text('Scan a report'), findsOneWidget);
    expect(find.text('Upload PDF or image'), findsOneWidget);
    expect(find.text('AES-256 VAULT · OCR ON THIS PHONE'), findsOneWidget);

    // Dismiss sheet
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Tap Trends Tab
    await tester.tap(find.text('Trends'));
    await tester.pumpAndSettle();
    expect(find.text('Longitudinal Biomarker Trends'), findsOneWidget);

    // Tap Ask & Prep Tab
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Visit brief'), findsOneWidget);
    expect(find.text('Answers cite the report they came from'), findsOneWidget);

    // Close Ask & Prep screen to return to Home
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // Tap Privacy Shield Icon in AppBar to open Privacy & Vault Center
    await tester.tap(find.byTooltip('Privacy Center'));
    await tester.pumpAndSettle();
    expect(find.text('Private by design.'), findsOneWidget);
    expect(find.text('Records stay\non this phone'), findsOneWidget);
    expect(find.text('Biometric App Lock'), findsOneWidget);

    // Verify "You" tab in bottom navigation is selected with title inside selection
    expect(find.text('You'), findsOneWidget);

    // Tap "Wipe vault" setting to verify sheet opens unobstructed
    await tester.ensureVisible(find.text('Wipe vault'));
    await tester.tap(find.text('Wipe vault'));
    await tester.pumpAndSettle();

    // Verify Wipe Vault bottom sheet is displayed
    expect(find.text('Wipe the entire vault?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Tap Cancel to dismiss sheet
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Wipe the entire vault?'), findsNothing);

    testDb.dispose();
  });

  testWidgets(
    'Navbar selection includes both icon and title within the selection container',
    (WidgetTester tester) async {
      final testDb = AppDatabase.openInMemory();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(testDb)],
          child: const SwaivaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap 'Timeline' tab to ensure selection
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();

      // Find the AnimatedContainer ancestor of the Timeline text:
      final timelineTextFinder = find.text('Timeline');
      expect(timelineTextFinder, findsOneWidget);

      final selectedContainerFinder = find.ancestor(
        of: timelineTextFinder,
        matching: find.byType(AnimatedContainer),
      );
      expect(selectedContainerFinder, findsOneWidget);

      final AnimatedContainer container = tester.widget<AnimatedContainer>(
        selectedContainerFinder,
      );
      final BoxDecoration decoration = container.decoration as BoxDecoration;
      expect(decoration.color, SwaivaColors.light.navActiveBg);

      // Both the icon and title text are descendants of the selection container
      expect(
        find.descendant(
          of: selectedContainerFinder,
          matching: find.byIcon(Icons.adjust_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: selectedContainerFinder,
          matching: find.text('Timeline'),
        ),
        findsOneWidget,
      );

      // Switch to 'You' tab
      await tester.tap(find.text('You'));
      await tester.pumpAndSettle();

      final youTextFinder = find.text('You');
      final youContainerFinder = find.ancestor(
        of: youTextFinder,
        matching: find.byType(AnimatedContainer),
      );
      final AnimatedContainer youContainer = tester.widget<AnimatedContainer>(
        youContainerFinder,
      );
      final BoxDecoration youDecoration =
          youContainer.decoration as BoxDecoration;
      expect(youDecoration.color, SwaivaColors.light.navActiveBg);

      // Both 'You' icon and title are inside the selection container
      expect(
        find.descendant(
          of: youContainerFinder,
          matching: find.byIcon(Icons.person_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: youContainerFinder,
          matching: find.text('You'),
        ),
        findsOneWidget,
      );

      testDb.dispose();
    },
  );

  testWidgets(
    'Timeline page renders document cards and navigates cleanly without layout assertion errors',
    (WidgetTester tester) async {
      final testDb = AppDatabase.openInMemory();

      final doc = DocumentEntry(
        id: 'doc-timeline-1',
        title: 'Comprehensive Metabolic Panel',
        docType: DocType.labReport,
        encryptedFilePath: 'doc1.enc',
        pageCount: 1,
        mimeType: 'application/pdf',
        providerName: 'Dr Lal PathLabs',
        reportDate: DateTime(2026, 3, 1).millisecondsSinceEpoch,
        importedAt: DateTime(2026, 3, 1).millisecondsSinceEpoch,
        processingStatus: ProcessingStatus.verified,
      );
      testDb.insertDocument(doc, profileId: 1);

      final obs = ObservationEntry(
        id: 'obs-timeline-1',
        docId: doc.id,
        canonicalCode: 'HBA1C',
        rawTestName: 'Glycosylated Hemoglobin',
        valueNumeric: 6.8,
        valueText: '6.8',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        refRangeRaw: '4.0 - 5.6',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc.reportDate!,
        pageNum: 1,
        bboxJson: '[0.1, 0.2, 0.4, 0.25]',
        confidence: 0.96,
      );
      testDb.insertObservations([obs], profileId: 1);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(testDb)],
          child: const SwaivaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Navigate to Timeline tab
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();

      // Verify card rendered on Timeline
      expect(find.text('Comprehensive Metabolic Panel'), findsOneWidget);

      // Switch to Home tab
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();

      // Switch back to Timeline tab
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();

      expect(find.text('Comprehensive Metabolic Panel'), findsOneWidget);

      testDb.dispose();
    },
  );

  testWidgets(
    'Top header and bottom navigation bar are hidden on Ask & Prep tab',
    (WidgetTester tester) async {
      final testDb = AppDatabase.openInMemory();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(testDb)],
          child: const SwaivaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // On initial tab (Timeline), header and navbar are visible
      expect(find.text('Timeline'), findsOneWidget);
      expect(find.text('Ask'), findsOneWidget);
      expect(find.text('PRIVATE HEALTH MEMORY'), findsOneWidget);
      expect(find.textContaining(', Alex'), findsOneWidget);

      // Navigate to Ask & Prep tab
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();

      // Verify Ask & Prep screen is displayed
      expect(find.text('Ask your records'), findsOneWidget);

      // Verify Top Header and Greeting Bar are hidden on Ask & Prep
      expect(find.text('PRIVATE HEALTH MEMORY'), findsNothing);
      expect(find.textContaining(', Alex'), findsNothing);

      // Verify Floating Bottom Navigation Bar is hidden (navigation labels gone)
      expect(find.text('Timeline'), findsNothing);
      expect(find.text('Trends'), findsNothing);

      // Verify bottom input bar / text field is accessible
      expect(find.byType(TextField), findsOneWidget);

      // Tap Close (X) button to return to Home
      expect(find.byTooltip('Close'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Verify returned to Home screen and top header & bottom navigation bar are visible again
      expect(find.text('Timeline'), findsOneWidget);
      expect(find.text('Trends'), findsOneWidget);
      expect(find.text('Ask'), findsOneWidget);
      expect(find.text('PRIVATE HEALTH MEMORY'), findsOneWidget);
      expect(find.textContaining(', Alex'), findsOneWidget);

      testDb.dispose();
    },
  );

  testWidgets(
    'Document detail page renders extracted fact markers with increased size and relocated position',
    (WidgetTester tester) async {
      final testDb = AppDatabase.openInMemory();

      final doc = DocumentEntry(
        id: 'doc-detail-1',
        title: 'Diagnostic Blood Report',
        docType: DocType.labReport,
        encryptedFilePath: 'doc_detail.enc',
        pageCount: 1,
        mimeType: 'application/pdf',
        providerName: 'NABL Diagnostic Lab',
        reportDate: DateTime(2026, 3, 1).millisecondsSinceEpoch,
        importedAt: DateTime(2026, 3, 1).millisecondsSinceEpoch,
        processingStatus: ProcessingStatus.verified,
      );
      testDb.insertDocument(doc, profileId: 1);

      final obs = ObservationEntry(
        id: 'obs-detail-1',
        docId: doc.id,
        canonicalCode: 'HBA1C',
        rawTestName: 'Glycosylated Hemoglobin',
        valueNumeric: 6.8,
        valueText: '6.8',
        unit: '%',
        refRangeLow: 4.0,
        refRangeHigh: 5.6,
        refRangeRaw: '4.0 - 5.6',
        abnormalFlag: AbnormalFlag.high,
        observedAt: doc.reportDate!,
        pageNum: 1,
        bboxJson: '[0.1, 0.2, 0.4, 0.25]',
        confidence: 0.96,
      );
      testDb.insertObservations([obs], profileId: 1);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(testDb),
            documentVaultRepositoryProvider.overrideWithValue(
              MockDocumentVaultRepository(
                db: testDb,
                vault: EncryptedVault(keystoreProvider: KeystoreProvider()),
              ),
            ),
          ],
          child: const SwaivaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Go to timeline
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();

      // Tap on document card to open Document Detail / Provenance Viewer
      expect(find.text('Diagnostic Blood Report'), findsOneWidget);
      await tester.tap(find.text('Diagnostic Blood Report'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify "EXTRACTED FROM THIS DOCUMENT" header is present
      expect(find.text('EXTRACTED FROM THIS DOCUMENT · TAP TO LOCATE'), findsOneWidget);

      // Verify biomarker marker pill is present
      // Chips name the test (D-035), not the internal code.
      final markerPillFinder = find.text('Glycosylated Hemoglobin 6.8 % · p1');
      expect(markerPillFinder, findsOneWidget);

      // Verify font size is increased (11.0)
      final pillStyle = DefaultTextStyle.of(
        tester.element(markerPillFinder),
      ).style;
      expect(pillStyle.fontSize, 11.0);

      // Tap the marker pill to locate and highlight on document
      await tester.tap(markerPillFinder);
      await tester.pumpAndSettle();

      // Verify active highlight box is rendered on the document
      expect(find.byKey(const Key('provenance-highlight-box')), findsOneWidget);

      testDb.dispose();
    },
  );
}
