import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/extraction/domain/on_device_drafts.dart';

/// Extractor fixes from `_coder/issues/006_issue_extractor-bugs-found-by-the-draft-benchmark.md`
/// (D-045). These run on the text path; the layout path shares the same
/// value, unit and name helpers.
void main() {
  late BiomarkerDictionary dict;
  late LocalDocumentExtractor extractor;
  setUpAll(() {
    dict = BiomarkerDictionary.fromJsonString(
      File('assets/data/biomarker_dictionary.json').readAsStringSync(),
    );
    extractor = LocalDocumentExtractor(dictionary: dict);
  });

  Map<String, ObservationEntry> extract(String text) => {
    for (final o
        in extractor.extractFromText(docId: 'd', rawText: text).observations)
      o.canonicalCode: o,
  };

  group('units are whole tokens', () {
    test('µg/dL is not read as g/dL', () {
      final rows = extract(
        'Serum Iron 68 µg/dL 65 - 175\n'
        'TIBC 352 mcg/dL 250 - 450\n'
        'Haemoglobin 13.8 g/dL 13.0 - 17.0\n',
      );
      expect(rows['IRON_SERUM']!.unit, 'μg/dL');
      expect(rows['TIBC']!.unit, 'μg/dL');
      expect(rows['HEMOGLOBIN']!.unit, 'g/dL');
    });

    test('ng/dL, mIU/mL, µmol/L and million/cumm are read as printed', () {
      final rows = extract(
        'Free T4 1.21 ng/dL 0.93 - 1.70\n'
        'FSH 6.2 mIU/mL\n'
        'Homocysteine 11.0 µmol/L 5 - 15\n'
        'RBC Count 4.8 million/cumm 4.5 - 5.5\n',
      );
      expect(rows['T4_FREE']!.unit, 'ng/dL');
      expect(rows['FSH']!.unit, 'mIU/mL');
      expect(rows['HOMOCYSTEINE']!.unit, 'μmol/L');
      expect(rows['RBC_COUNT']!.unit, 'million/μL');
    });

    test('"fl" inside a word such as "Flag" is not a unit', () {
      final rows = extract('Total Cholesterol 212 Flag: H 125 - 200\n');
      expect(rows['CHOL_TOTAL']!.valueText, '212');
      expect(rows['CHOL_TOTAL']!.unit, isNot('fL'));
    });

    test('a draft keeps g/dL only when g/dL itself is printed', () {
      ObservationEntry obs(String unit) => ObservationEntry(
        id: 'o',
        docId: 'd',
        canonicalCode: 'IRON_SERUM',
        rawTestName: 'Serum Iron',
        valueText: '68',
        unit: unit,
        abnormalFlag: AbnormalFlag.unknown,
        observedAt: 0,
        pageNum: 1,
        bboxJson: '[0,0,1,1]',
        confidence: 0.9,
      );
      expect(
        OnDeviceDrafts.fromObservations(
          [obs('g/dL')],
          ocrText: 'Serum Iron 68 µg/dL',
          dictionary: dict,
        ).single.unit,
        '',
      );
      expect(
        OnDeviceDrafts.fromObservations(
          [obs('μg/dL')],
          ocrText: 'Serum Iron 68 µg/dL',
          dictionary: dict,
        ).single.unit,
        'μg/dL',
      );
    });
  });

  group('thousands commas', () {
    test('Western and Indian grouping in values and ranges', () {
      final rows = extract(
        'Total Leukocyte Count 7,800 /cumm 4,000 - 11,000\n'
        'Platelet Count 2,50,000 /cumm 1,50,000 - 4,50,000\n',
      );
      final wbc = rows['WBC_COUNT']!;
      expect(wbc.valueText, '7,800');
      expect(wbc.valueNumeric, 7800);
      expect(wbc.refRangeLow, 4000);
      expect(wbc.refRangeHigh, 11000);
      final plt = rows['PLATELET_COUNT']!;
      expect(plt.valueNumeric, 250000);
      expect(plt.refRangeLow, 150000);
      expect(plt.refRangeHigh, 450000);
      expect(plt.refRangeRaw, '1,50,000 - 4,50,000');
    });

    test('a comma between separate numbers is not grouping', () {
      final rows = extract('Neutrophils 62, 40 - 80\n');
      expect(rows['NEUTROPHILS']!.valueNumeric, 62);
    });
  });

  group('a digit in the test name', () {
    test('the value on the next line is joined', () {
      final rows = extract(
        'Free T4\n1.21 ng/dL 0.93 - 1.70\n'
        'HbA1c\n6.4 % 4.0 - 5.6\n'
        'Vitamin B12\n245 pg/mL 211 - 911\n',
      );
      expect(rows['T4_FREE']!.valueText, '1.21');
      expect(rows['HBA1C']!.valueText, '6.4');
      expect(rows['VIT_B12']!.valueText, '245');
    });

    test('a value on the same line still wins', () {
      final rows = extract('Free T3 3.4 pg/mL 2.0 - 4.4\nTSH 2.1\n');
      expect(rows['T3_FREE']!.valueText, '3.4');
    });
  });

  test('a hyphen inside a name is kept', () {
    final rows = extract(
      'Non-HDL Cholesterol 174 mg/dL < 130\n'
      'RDW-SD 44.1 fL 39 - 46\n',
    );
    expect(rows['CHOL_NON_HDL']!.rawTestName, 'Non-HDL Cholesterol');
    expect(rows['RDW_SD']!.rawTestName, 'RDW-SD');
  });

  group('tables read column by column', () {
    test('names, values, units and ranges are paired', () {
      final rows = extract(
        'Test Name\nSerum Sodium\nSerum Potassium\n'
        'Serum Chloride\nResult\n139\n4.6 H\n101\nUnit\nmEq/L\nmEq/L\n'
        'mEq/L\nReference Range\n136 - 145\n3.5 - 5.1\n98 - 107\n',
      );
      expect(rows['SODIUM']!.valueText, '139');
      expect(rows['POTASSIUM']!.valueText, '4.6');
      expect(rows['POTASSIUM']!.refRangeRaw, '3.5 - 5.1');
      expect(rows['CHLORIDE']!.unit, 'mEq/L');
    });

    test('values without units or ranges are still paired', () {
      final rows = extract('Serum Sodium\nSerum Potassium\n139\n4.6\n');
      // Not 139 for potassium: the line under a bare name is not its value.
      expect(rows['SODIUM']!.valueText, '139');
      expect(rows['POTASSIUM']!.valueText, '4.6');
    });

    test('fewer values than names: nothing is paired', () {
      final rows = extract(
        'Serum Sodium\nSerum Potassium\nSerum Chloride\n'
        'Result\n139\n4.6\nEnd of report\n',
      );
      expect(rows, isEmpty);
    });

    test('more values than names: nothing is paired', () {
      final rows = extract('Serum Sodium\nSerum Potassium\n139\n4.6\n101\n');
      expect(rows, isEmpty);
    });

    test('values far below the names (3+ lines) are not paired', () {
      final rows = extract(
        'Serum Sodium\nSerum Potassium\nNotes\n'
        'Fasting sample\nCollected at home\n139\n4.6\n',
      );
      expect(rows, isEmpty);
    });
  });
}
