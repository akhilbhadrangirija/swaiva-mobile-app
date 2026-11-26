import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/domain/observation_edit.dart';
import 'package:swaiva_app/features/extraction/domain/on_device_drafts.dart';

/// Extractor bugs from the phone-photo field test
/// (`_coder/issues/008_issue_extractor-bugs-from-the-phone-photo-field-test.md`,
/// plan 003). Lines are the OCR text of the photos, or made-up rows in the
/// same shape.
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
        in extractor
            .extractFromText(docId: 'd', rawText: text, printedOnly: true)
            .observations)
      o.canonicalCode: o,
  };

  Map<String, DraftResult> drafts(String text) => {
    for (final d in OnDeviceDrafts.fromText(text, extractor))
      dict.matchCanonicalCode(d.testName) ?? d.testName: d,
  };

  group('step 1: a decimal comma is a decimal point', () {
    test('the photo line: 0,17 is 0.17, shown with a point', () {
      final o = extract('ABSOLUTE MONOCYTE COUNT 0,17 Low')['MONOCYTES_ABS']!;
      expect(o.valueNumeric, 0.17);
      expect(o.valueText, '0.17');
    });

    test('4,78 and 14,2 are decimals', () {
      final rbc = extract('RED BLOOD CELL COUNT 4,78 4.5-5.5')['RBC_COUNT']!;
      expect(rbc.valueNumeric, 4.78);
      expect(rbc.valueText, '4.78');
      final hb = extract('HEMOGLOBIN 14,2 13.0 - 17.0 g/dL')['HEMOGLOBIN']!;
      expect(hb.valueNumeric, 14.2);
    });

    test('a decimal comma inside a range is shown with a point', () {
      final o = extract('HEMOGLOBIN 14.2 13.0 - 17,0 g/dL')['HEMOGLOBIN']!;
      expect(o.refRangeRaw, '13.0 - 17.0');
      expect(o.refRangeLow, 13.0);
      expect(o.refRangeHigh, 17.0);
    });

    test('thousands grouping stays grouping', () {
      final rows = extract(
        'Total WBC Count 7,800 /cumm 4,000 - 11,000\n'
        'Platelet Count 2,50,000 /cumm 1,50,000 - 4,10,000\n',
      );
      expect(rows['WBC_COUNT']!.valueNumeric, 7800);
      expect(rows['WBC_COUNT']!.valueText, '7,800');
      expect(rows['WBC_COUNT']!.refRangeHigh, 11000);
      expect(rows['PLATELET_COUNT']!.valueNumeric, 250000);
      expect(rows['PLATELET_COUNT']!.refRangeLow, 150000);
      expect(rows['PLATELET_COUNT']!.refRangeHigh, 410000);
      expect(rows['PLATELET_COUNT']!.refRangeRaw, '1,50,000 - 4,10,000');
    });

    test('a draft row with a decimal comma shows and saves 0.17', () {
      final d = drafts(
        'ABSOLUTE MONOCYTE COUNT 0,17 Low 0.2 - 1.0 thou/uL\n',
      )['MONOCYTES_ABS']!;
      expect(d.valueText, '0.17');
      expect(d.valueNumeric, 0.17);
      // 0.17 against 0.2 - 1.0 is low, not far outside: no check.
      expect(d.check, isNull);
    });

    test('a draft row far outside its range still asks for a check', () {
      final d = drafts(
        'ABSOLUTE MONOCYTE COUNT 0,01 Low 0.2 - 1.0 thou/uL\n',
      )['MONOCYTES_ABS']!;
      expect(d.valueText, '0.01');
      expect(d.check, isNotNull);
    });

    test('checkFor reads a typed decimal comma', () {
      expect(
        OnDeviceDrafts.checkFor(
          valueText: '0,17',
          refText: '0.2 - 1.0',
          confidence: 0.92,
        ),
        isNull,
      );
    });

    test('DraftResult reads decimal commas in values and ranges', () {
      expect(DraftResult(valueText: '0,17').valueNumeric, 0.17);
      expect(DraftResult(valueText: '1,20,000').valueNumeric, 120000);
      expect(DraftResult.parseRange('13.0 - 17,0'), (13.0, 17.0));
      expect(DraftResult.parseRange('1,50,000 - 4,10,000'), (
        150000.0,
        410000.0,
      ));
      expect(DraftResult.parseRange('< 0,85'), (null, 0.85));
    });

    test('a value shown with a point counts as printed with a comma', () {
      expect(DraftResult.isPrintedIn('0.17', 'COUNT 0,17 Low'), isTrue);
      expect(DraftResult.isPrintedIn('4.78', 'COUNT 4,78 4.5-5.5'), isTrue);
      // 7.800 is not 7,800 (grouping): still not printed.
      expect(DraftResult.isPrintedIn('7.800', 'WBC 7,800'), isFalse);
      expect(DraftResult.isPrintedIn('0.18', 'COUNT 0,17 Low'), isFalse);
      // Part of a comma number is not printed on its own.
      expect(DraftResult.isPrintedIn('17', 'COUNT 0,17 Low'), isFalse);
      expect(DraftResult.isPrintedIn('7', 'WBC 7,800'), isFalse);
      expect(DraftResult.isPrintedIn('7,800', 'WBC 7,800 /cumm'), isTrue);
      expect(DraftResult.isPrintedIn('3.3', 'NLR = 3.3, 46.1%'), isTrue);
    });

    test('an edited value reads a decimal comma', () {
      expect(ObservationEdit.parseValue('0,17'), 0.17);
      expect(ObservationEdit.parseValue('1,20,000'), 120000);
    });
  });
}
