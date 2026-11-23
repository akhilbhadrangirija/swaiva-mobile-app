import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';

void main() {
  late BiomarkerDictionary dictionary;

  setUp(() {
    // Load bundled JSON directly from assets/data/biomarker_dictionary.json
    final jsonFile = File('assets/data/biomarker_dictionary.json');
    final jsonString = jsonFile.readAsStringSync();
    dictionary = BiomarkerDictionary.fromJsonString(jsonString);
  });

  test(
    'Alias mapping resolves Indian lab test synonyms to canonical codes',
    () {
      expect(dictionary.matchCanonicalCode('Glycosylated Hemoglobin'), 'HBA1C');
      expect(dictionary.matchCanonicalCode('HbA1c'), 'HBA1C');
      expect(dictionary.matchCanonicalCode('Hemoglobin A1c'), 'HBA1C');
      expect(
        dictionary.matchCanonicalCode('Fasting Blood Sugar (FBS)'),
        'GLU_FASTING',
      );
      expect(dictionary.matchCanonicalCode('Total Cholesterol'), 'CHOL_TOTAL');
      expect(dictionary.matchCanonicalCode('LDL - Calculated'), 'CHOL_LDL');
      expect(
        dictionary.matchCanonicalCode('Thyroid Stimulating Hormone (TSH)'),
        'TSH',
      );
      expect(
        dictionary.matchCanonicalCode('Total Leukocyte Count (TLC)'),
        'WBC_COUNT',
      );
      expect(dictionary.matchCanonicalCode('Serum Creatinine'), 'CREATININE');
      expect(dictionary.matchCanonicalCode('SGOT / AST'), 'SGOT_AST');
      expect(
        dictionary.matchCanonicalCode('25-Hydroxy Vitamin D'),
        'VIT_D_25OH',
      );
    },
  );

  test('Standardize units normalizes common Indian lab variations', () {
    expect(dictionary.standardizeUnit('mg/dl'), 'mg/dL');
    expect(dictionary.standardizeUnit('MG/DL'), 'mg/dL');
    expect(dictionary.standardizeUnit('mg / dL'), 'mg/dL');
    expect(dictionary.standardizeUnit('percent'), '%');
    expect(dictionary.standardizeUnit('gm/dl'), 'g/dL');
    expect(dictionary.standardizeUnit('u/l'), 'U/L');
    expect(dictionary.standardizeUnit('uiu/ml'), 'μIU/mL');
  });

  test('Parse reference range extracts numeric bounds', () {
    final r1 = dictionary.parseReferenceRange('4.0 - 5.6');
    expect(r1.low, 4.0);
    expect(r1.high, 5.6);

    final r2 = dictionary.parseReferenceRange('< 200');
    expect(r2.low, 0.0);
    expect(r2.high, 200.0);

    final r3 = dictionary.parseReferenceRange('70.0 - 99.0');
    expect(r3.low, 70.0);
    expect(r3.high, 99.0);
  });

  test('Deterministic abnormal flag calculation', () {
    expect(
      dictionary.computeAbnormalFlag(value: 6.8, refLow: 4.0, refHigh: 5.6),
      AbnormalFlag.high,
    );
    expect(
      dictionary.computeAbnormalFlag(value: 5.0, refLow: 4.0, refHigh: 5.6),
      AbnormalFlag.normal,
    );
    expect(
      dictionary.computeAbnormalFlag(value: 3.2, refLow: 4.0, refHigh: 5.6),
      AbnormalFlag.low,
    );
    expect(
      dictionary.computeAbnormalFlag(value: null, refLow: 4.0, refHigh: 5.6),
      AbnormalFlag.unknown,
    );
  });
}
