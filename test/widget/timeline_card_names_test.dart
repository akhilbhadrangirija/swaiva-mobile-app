import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/features/timeline/presentation/widgets/timeline_document_card.dart';

void main() {
  testWidgets('out-of-range flags show the test name, not the code', (
    tester,
  ) async {
    final at = DateTime(2026, 10, 25).millisecondsSinceEpoch;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TimelineDocumentCard(
              document: DocumentEntry(
                id: 'd1',
                title: 'Northwind Diagnostics · Lipid and vitamin check',
                docType: DocType.labReport,
                encryptedFilePath: 'x.enc',
                mimeType: 'application/pdf',
                reportDate: at,
                importedAt: at,
                processingStatus: ProcessingStatus.verified,
              ),
              observations: [
                ObservationEntry(
                  id: 'ldl',
                  docId: 'd1',
                  canonicalCode: 'CHOL_LDL',
                  rawTestName: 'LDL Cholesterol',
                  valueNumeric: 118,
                  valueText: '118',
                  unit: 'mg/dL',
                  refRangeHigh: 100,
                  refRangeRaw: '< 100',
                  abnormalFlag: AbnormalFlag.high,
                  observedAt: at,
                  pageNum: 1,
                  bboxJson: '[0,0,1,1]',
                  confidence: 0.98,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('LDL Cholesterol 118'), findsOneWidget);
    expect(find.textContaining('CHOL_LDL'), findsNothing);
  });
}
