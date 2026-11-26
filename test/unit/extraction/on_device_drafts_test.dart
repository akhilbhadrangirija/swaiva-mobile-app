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
  double confidence = 0.9,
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
  confidence: confidence,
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

  group('check this value (issue 007, plan step 5)', () {
    /// The draft's check reason for one row; the row's value and range are
    /// also the OCR text, so they count as printed.
    String? checkOf(
      String value,
      String range, {
      String code = 'CREATININE',
      double confidence = 0.92,
    }) => OnDeviceDrafts.fromObservations(
      [
        _obs(
          code: code,
          name: 'Test',
          value: value,
          refRaw: range.isEmpty ? null : range,
          confidence: confidence,
        ),
      ],
      ocrText: 'Test $value $range',
      dictionary: dict,
    ).single.check;

    test('far outside a closed printed range', () {
      expect(checkOf('84', '0.55-1.1'), isNotNull); // creatinine 8.1
      expect(checkOf('82', '8.8- 10.6'), isNotNull); // calcium 8.2
      expect(checkOf('125', '13.0-17.0'), isNotNull); // Hb 12.5
      expect(checkOf('3', '315-365'), isNotNull); // MCHC 32.8
      expect(checkOf('2', '20.0 - 45.0'), isNotNull); // lymphocytes 20
    });

    test('a negative value where the printed range starts at 0 or more', () {
      expect(checkOf('-23.5', '2-10'), isNotNull);
      expect(checkOf('-2467.5', '200-1000'), isNotNull);
      expect(checkOf('-1', '< 5'), isNotNull);
      expect(checkOf('-1', '0 - 5'), isNotNull);
    });

    test('a value the extractor read among other numbers', () {
      expect(checkOf('2', '', confidence: 0.5), isNotNull);
    });

    test('no hint on ordinary results', () {
      expect(checkOf('13.5', '13-17'), isNull);
      expect(checkOf('250', '70-100'), isNull); // 2.5 times the top
      expect(checkOf('11.8', '13.0 - 17.0'), isNull); // low, not far
      expect(checkOf('9999', ''), isNull); // nothing printed to compare
    });

    test('many times an open cut-off is a real result', () {
      expect(checkOf('150', '< 5'), isNull); // CRP
      expect(checkOf('160.50', '< 64.00'), isNull); // IgE
      expect(
        checkOf('480', '0-41'),
        isNull,
      ); // ALT: a range from 0 is a cut-off
    });

    test('known trade-off: a very low real count gets the hint', () {
      expect(checkOf('20000', '150000 - 450000'), isNotNull);
    });

    test('fromText flags the field-test misreads', () {
      final rows = {
        for (final r in OnDeviceDrafts.fromText(
          'SERUM CREATININE H 84 mg/dl 0.55-1.1\n'
          'LYMPHOCYTES 2 20 * 20.0 - 45.0\n'
          'Monocytes Percentage -23.5 % 2-10\n'
          'Hemoglobin 15 g/dl 13-18\n',
          LocalDocumentExtractor(dictionary: dict),
        ))
          DraftSaver.codeFor(dict, r.testName): r.check,
      };
      expect(rows['CREATININE'], isNotNull);
      expect(rows['LYMPHOCYTES'], isNotNull);
      expect(rows['MONOCYTES'], isNotNull);
      expect(rows['HEMOGLOBIN'], isNull);
    });
  });
}
