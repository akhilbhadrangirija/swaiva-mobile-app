import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';
import 'package:swaiva_app/features/extraction/domain/on_device_drafts.dart';

ObservationEntry _obs({
  required String code,
  required String name,
  required String value,
  String? unit,
  String? refRaw,
  double? refLow,
  double? refHigh,
}) => ObservationEntry(
  id: 'o-$code',
  docId: 'd',
  canonicalCode: code,
  rawTestName: name,
  valueNumeric: double.tryParse(value),
  valueText: value,
  unit: unit,
  refRangeLow: refLow,
  refRangeHigh: refHigh,
  refRangeRaw: refRaw,
  abnormalFlag: AbnormalFlag.unknown,
  observedAt: 0,
  pageNum: 1,
  bboxJson: '[0,0,1,1]',
  confidence: 0.9,
);

void main() {
  late BiomarkerDictionary dict;
  setUpAll(() {
    dict = BiomarkerDictionary.fromJsonString(
      File('assets/data/biomarker_dictionary.json').readAsStringSync(),
    );
  });

  group('fromObservations shows only what is printed', () {
    test('drops a row whose value is not printed in the OCR text', () {
      final rows = OnDeviceDrafts.fromObservations([
        _obs(code: 'TSH', name: 'TSH', value: '3.1'),
        _obs(code: 'HBA1C', name: 'HbA1c', value: '6.8'),
      ], ocrText: 'TSH 3.1\nHbA1c 6.81 %');
      expect(rows.map((r) => r.valueText), [
        '3.1',
      ], reason: '6.8 is only part of 6.81, not printed on its own');
      expect(rows.single.source, DraftSource.onDevice);
    });

    test('uses the printed range only, never the dictionary default', () {
      final rows = OnDeviceDrafts.fromObservations([
        _obs(
          code: 'TSH',
          name: 'TSH',
          value: '3.1',
          refLow: 0.4,
          refHigh: 4.0, // dictionary default; no range printed
        ),
        _obs(
          code: 'GLU_FASTING',
          name: 'Fasting Glucose',
          value: '110',
          refRaw: '70-100',
          refLow: 70,
          refHigh: 100,
        ),
      ], ocrText: 'TSH 3.1\nFasting Glucose 110 mg/dL 70-100');
      expect(rows[0].refText, '');
      expect(rows[1].refText, '70-100');
    });

    test('keeps a unit only when it is printed (or a spelling of it)', () {
      final rows = OnDeviceDrafts.fromObservations(
        [
          _obs(code: 'TSH', name: 'TSH', value: '3.1', unit: 'μIU/mL'),
          _obs(
            code: 'VIT_B12',
            name: 'Vitamin B12',
            value: '245',
            unit: 'pg/mL',
          ),
          _obs(
            code: 'PLATELET_COUNT',
            name: 'Platelet Count',
            value: '2.5',
            unit: 'lakh/μL',
          ),
          _obs(code: 'HBA1C', name: 'HbA1c', value: '6.1', unit: '%'),
        ],
        ocrText:
            'TSH 3.1\nVitamin B12 245 pg / ml\n'
            'Platelet Count 2.5 lakh/cumm\nHbA1c 6.1 %',
        dictionary: dict,
      );
      expect(rows.map((r) => r.unit), ['', 'pg/mL', 'lakh/μL', '%']);
    });

    test('one row per test, first wins', () {
      final rows = OnDeviceDrafts.fromObservations([
        _obs(code: 'TSH', name: 'TSH', value: '3.1'),
        _obs(code: 'TSH', name: 'TSH (repeat)', value: '2.9'),
      ], ocrText: 'TSH 3.1\nTSH (repeat) 2.9');
      expect(rows.single.valueText, '3.1');
    });
  });

  test('fromText reads a plain-text report without a database', () {
    const text =
        'Fictional Diagnostics\nPatient Name: Ravi Kumar\n'
        'Collected 20/08/2026\n'
        'Fasting Glucose 110 mg/dL 70-100\n'
        'Haemoglobin 13.5 g/dL 13.0 - 17.0\n'
        'TSH 3.1\n'
        'Total Cholesterol 189 mg/dL < 200\n';
    final rows = OnDeviceDrafts.fromText(
      text,
      LocalDocumentExtractor(dictionary: dict),
    );
    final byName = {for (final r in rows) r.testName: r};

    expect(
      byName.keys,
      containsAll([
        'Fasting Glucose',
        'Haemoglobin',
        'TSH',
        'Total Cholesterol',
      ]),
    );
    expect(byName['Fasting Glucose']!.valueText, '110');
    expect(byName['Fasting Glucose']!.unit, 'mg/dL');
    expect(byName['Fasting Glucose']!.refText, '70-100');
    expect(byName['Total Cholesterol']!.refText, '< 200');
    expect(byName['TSH']!.unit, '');
    expect(byName['TSH']!.refText, '');
    for (final r in rows) {
      expect(r.testName, isNot(contains('Ravi')));
      expect(r.valueText, isNot(contains('2026')));
    }
  });

  test('a hyphenated name is saved under the test it was read as (D-044)', () {
    // The extractor strips hyphens from the printed name: "Non-HDL
    // Cholesterol" became "NonHDL Cholesterol", which DraftSaver filed
    // under total cholesterol.
    const text =
        'Total Cholesterol 212 mg/dL < 200\n'
        'Non-HDL Cholesterol 174 mg/dL < 130\n'
        'RDW-CV 13.4 % 11.6 - 14.0\n'
        'RDW-SD 44.1 fL 39 - 46\n';
    final rows = OnDeviceDrafts.fromText(
      text,
      LocalDocumentExtractor(dictionary: dict),
    );
    final saved = {
      for (final r in rows) DraftSaver.codeFor(dict, r.testName): r.valueText,
    };
    expect(saved, {
      'CHOL_TOTAL': '212',
      'CHOL_NON_HDL': '174',
      'RDW_CV': '13.4',
      'RDW_SD': '44.1',
    });
  });

  test('fromText on empty text gives no rows', () {
    expect(
      OnDeviceDrafts.fromText('  \n', LocalDocumentExtractor(dictionary: dict)),
      isEmpty,
    );
  });
}
