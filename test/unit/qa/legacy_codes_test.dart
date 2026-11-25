import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/normalizer/legacy_codes.dart';
import 'package:swaiva_app/features/qa/domain/qa_tool_dispatcher.dart';

/// D-032: the prototype's demo codes were not dictionary codes, so Ask
/// found no fasting glucose although the timeline showed it.
void main() {
  test('every code the app maps to exists in the shipped dictionary', () {
    final raw = jsonDecode(
      File('assets/data/biomarker_dictionary.json').readAsStringSync(),
    );
    final items = raw is List
        ? raw
        : (raw as Map).values.firstWhere((v) => v is List) as List;
    final codes = {for (final b in items) (b as Map)['code'] as String};
    for (final code in LegacyCodes.toDictionary.values) {
      expect(codes, contains(code), reason: code);
    }
    final demo = File('lib/features/demo/demo_seed.dart').readAsStringSync();
    for (final m in RegExp(r"DemoResult\(\s*'([A-Z0-9_]+)'").allMatches(demo)) {
      expect(codes, contains(m.group(1)), reason: 'demo code ${m.group(1)}');
    }
  });

  test('equivalents cover both spellings', () {
    expect(
      LegacyCodes.equivalents('GLU_FASTING'),
      unorderedEquals(['GLU_FASTING', 'GLUCOSE_FASTING']),
    );
    expect(
      LegacyCodes.equivalents('GLUCOSE_FASTING'),
      unorderedEquals(['GLU_FASTING', 'GLUCOSE_FASTING']),
    );
    expect(LegacyCodes.equivalents('HBA1C'), ['HBA1C']);
  });

  test('Ask finds a test stored under either code, oldest to newest', () {
    final db = AppDatabase.openInMemory();
    addTearDown(db.dispose);
    db.insertDocument(
      DocumentEntry(
        id: 'd1',
        title: 'Riverside panel',
        docType: DocType.labReport,
        encryptedFilePath: 'vault/d1.enc',
        mimeType: 'application/pdf',
        reportDate: DateTime(2026, 5, 1).millisecondsSinceEpoch,
        importedAt: DateTime(2026, 5, 1).millisecondsSinceEpoch,
        processingStatus: ProcessingStatus.verified,
      ),
      profileId: 1,
    );
    ObservationEntry obs(String id, String code, double v, DateTime at) =>
        ObservationEntry(
          id: id,
          docId: 'd1',
          canonicalCode: code,
          rawTestName: 'Fasting Glucose',
          valueNumeric: v,
          valueText: v.toStringAsFixed(0),
          unit: 'mg/dL',
          refRangeLow: 70,
          refRangeHigh: 100,
          refRangeRaw: '70-100',
          abnormalFlag: AbnormalFlag.normal,
          observedAt: at.millisecondsSinceEpoch,
          pageNum: 1,
          bboxJson: '[0,0,1,1]',
          confidence: 0.9,
        );
    db.insertObservations([
      obs('old', 'GLUCOSE_FASTING', 88, DateTime(2026, 3, 1)),
      obs('new', 'GLU_FASTING', 95, DateTime(2026, 5, 1)),
    ], profileId: 1);

    final dict = BiomarkerDictionary([
      BiomarkerDefinition(
        code: 'GLU_FASTING',
        name: 'Fasting Glucose',
        category: 'Glycemic Control',
        description: '',
        canonicalUnit: 'mg/dL',
        refLow: 70,
        refHigh: 100,
        aliases: ['fasting glucose'],
      ),
    ]);
    final r = QaToolDispatcher(
      db: db,
      dictionary: dict,
      profileId: 1,
    ).tryDispatch('Show the trend of my fasting glucose')!;
    expect(r.observations.map((o) => o.id), ['old', 'new']);
  });
}
