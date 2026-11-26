import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';

/// Extractor cases from the image field test
/// (`_coder/issues/007_issue_extractor-cases-from-the-image-field-test.md`,
/// plan 002). Lines are the OCR text of the sample reports, or made-up rows
/// in the same shape.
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

  /// One ML Kit line per entry, each on its own row (y grows by 40).
  Map<String, ObservationEntry> extractLayout(List<String> lines) {
    final textLines = [
      for (var i = 0; i < lines.length; i++)
        TextLine(
          text: lines[i],
          elements: const [],
          boundingBox: Rect.fromLTWH(40, 100.0 + 40 * i, 600, 20),
          recognizedLanguages: const ['en'],
          cornerPoints: const [],
          confidence: 0.95,
          angle: 0.0,
        ),
    ];
    final recognized = RecognizedText(
      text: lines.join('\n'),
      blocks: [
        TextBlock(
          text: lines.join('\n'),
          lines: textLines,
          boundingBox: Rect.fromLTWH(40, 100, 600, 40.0 * lines.length),
          recognizedLanguages: const ['en'],
          cornerPoints: const [],
        ),
      ],
    );
    return {
      for (final o
          in extractor
              .extractFromRecognizedText(
                docId: 'd',
                recognizedText: recognized,
                imageWidth: 1000,
                imageHeight: 1400,
              )
              .observations)
        o.canonicalCode: o,
    };
  }

  group('1a: patient and report details are not results', () {
    const ageLine =
        'Age/Gender : 33 Years/Male Received Date : 01/03/2025 1:36 AM rate sat';

    test('the age line from the field test gives no row', () {
      expect(extract('$ageLine\n'), isEmpty);
      expect(extractLayout([ageLine]), isEmpty);
    });

    test('label lines from the sample reports are patient details', () {
      for (final line in [
        ageLine,
        'Age / Sex : 40 Year / Male Be ss aa Barcode . PU a',
        'Name of Patient: [name] Collection on : 31-03-2025',
        'Rererred By Dr. : [name] fi! Reporting Date: 31-03-2025',
        'Gender/Age : Male / 25 Year Bill No. : LAB1007',
        'Patient Name : [name] Patient Code : 169960554379',
        'Age/Sex :35YAS/F Registered on : 26/10/2026 02:16 PM',
        'Referred by: [name] Collectedon —_; 26/10/2026 02:28 PM',
        'PATIENT NAME [name] DOES SEX 45y - Male',
        'UHID [id] REPORT ID [id]',
        'Sex = Male Road, 03:11 PM 02 Dec, 21',
        'PID: 555 Ref. By: [name]',
        'Mobile: +91 12345 67890 Received On: 31-05-2026 08:05',
        'Ref. By : Self Sample ID : 40021',
      ]) {
        expect(
          LocalDocumentExtractor.isPatientDetail(line),
          isTrue,
          reason: line,
        );
      }
    });

    test('result rows are not patient details', () {
      for (final line in [
        'Testosterone, Total (Male) 512 ng/dL 264 - 916',
        'HbA1c 6.1 % 4.0 - 5.6 Method: HPLC, calibrated 01/09/2026',
        'Sex Hormone Binding Globulin 45 nmol/L 18 - 54',
        'Estimated Average Glucose (eAG) 126 mg/dL',
        'Basophils Percentage 1 % 0-1',
        'LIPID PROFILE',
        'Hemoglobin 13.5 g/dL Male: 13 - 17 Female: 12 - 15',
      ]) {
        expect(
          LocalDocumentExtractor.isPatientDetail(line),
          isFalse,
          reason: line,
        );
      }
    });

    test('a row with "Male" or a date in its method text still reads', () {
      final rows = extract(
        'Testosterone, Total (Male) 512 ng/dL 264 - 916\n'
        'HbA1c 6.1 % 4.0 - 5.6 Method: HPLC, calibrated 01/09/2026\n',
      );
      expect(rows['TESTOSTERONE_TOTAL']!.valueText, '512');
      expect(rows['HBA1C']!.valueText, '6.1');
    });

    test('a patient line is never joined as the next line\'s value', () {
      final rows = extract('Haemoglobin\nAge : 33 Years Sex : Male\n');
      expect(rows, isEmpty);
    });
  });

  group(
    '1b: an alias that loses a symbol when cleaned matches only exactly',
    () {
      test('"sat %" no longer matches the word "sat" in a line', () {
        expect(
          dict.matchCanonicalCode('Received Date 1:36 AM rate sat'),
          isNull,
        );
        expect(dict.matchCanonicalCode('sat %'), 'TRANSFERRIN_SAT');
        expect(
          dict.matchCanonicalCode('Transferrin Saturation 19.3 % 20 - 50'),
          'TRANSFERRIN_SAT',
        );
      });
    },
  );

  group('1c: the substring fallback starts at a word', () {
    test('IgE is its own test, not globulin', () {
      expect(
        dict.matchCanonicalCode('IMMUNOGLOBULIN IgE, SERUM 160.50'),
        'IGE_TOTAL',
      );
      expect(dict.matchCanonicalCode('Total IgE 212 IU/mL'), 'IGE_TOTAL');
      final rows = extract(
        'IMMUNOGLOBULIN IgE, SERUM 160.50 VeryHigh < 64.00\n',
      );
      expect(rows.keys, ['IGE_TOTAL']);
      expect(rows['IGE_TOTAL']!.valueText, '160.50');
      expect(
        extract('Total IgE 160.50 kUA/L < 64.00\n')['IGE_TOTAL']!.unit,
        'kUA/L',
      );
    });

    test('another immunoglobulin is not filed as globulin', () {
      expect(dict.matchCanonicalCode('Immunoglobulin A 250 mg/dL'), isNull);
    });

    test('Globulin alone and a value glued to a name still resolve', () {
      expect(dict.matchCanonicalCode('Globulin 2.9 g/dL'), 'GLOBULIN');
      expect(dict.matchCanonicalCode('Serum Globulin 2.9'), 'GLOBULIN');
      expect(dict.matchCanonicalCode('Hemoglobin13.5 g/dL'), 'HEMOGLOBIN');
    });
  });

  group('1d: a section header never takes another test\'s value', () {
    test('header above another test: each test keeps its own value', () {
      const text =
          'Erythrocytes Count (RBC)\n'
          'Hemoglobin 15 g/dl 13-18\n'
          'Total Red Blood Cell (RBC) 5.5 10^6 /uL 4.0-5.40\n';
      for (final rows in [
        extract(text),
        extractLayout(text.trim().split('\n')),
      ]) {
        expect(rows['HEMOGLOBIN']!.valueText, '15');
        expect(rows['RBC_COUNT']!.valueText, '5.5');
      }
    });

    test('header naming the same test: the row\'s own name wins', () {
      const text =
          'HEMOGLOBIN\n'
          'Hemoglobin (Hb) 12.5 Low 13.0-17.0 g/dL\n'
          'RBC COUNT\n'
          'Total RBC count 5.2 4.5-5.5 mill/cumm\n';
      for (final rows in [
        extract(text),
        extractLayout(text.trim().split('\n')),
      ]) {
        expect(rows['HEMOGLOBIN']!.rawTestName, 'Hemoglobin (Hb)');
        expect(rows['HEMOGLOBIN']!.valueText, '12.5');
        expect(rows['RBC_COUNT']!.rawTestName, 'Total RBC count');
        expect(rows['RBC_COUNT']!.valueText, '5.2');
      }
    });

    test('the layout path reads a header\'s row once, not again as a '
        'generic row', () {
      final rows = extractLayout([
        'HEMOGLOBIN',
        'Hemoglobin (Hb) 12.5 Low 13.0-17.0 g/dL',
      ]);
      expect(rows.keys, ['HEMOGLOBIN']);
    });

    test('a value on the next line is still joined', () {
      final rows = extract('Haemoglobin\n13.8 g/dL 13.0 - 17.0\n');
      expect(rows['HEMOGLOBIN']!.valueText, '13.8');
      final layout = extractLayout(['Haemoglobin', '13.8 g/dL 13.0 - 17.0']);
      expect(layout['HEMOGLOBIN']!.valueText, '13.8');
    });
  });

  group('1e: PDW-CV and PDW-SD have their own codes', () {
    test('both rows of a report are kept; plain PDW stays PDW', () {
      final rows = extract(
        'PDW-SD 10 fL 9.9-17.0\n'
        'PDW-CV 35 L % 37.8-37.8\n',
      );
      expect(rows['PDW_SD']!.valueText, '10');
      expect(rows['PDW_CV']!.valueText, '35');
      expect(
        dict.matchCanonicalCode('Platelet Distribution Width (PDW) 18 %'),
        'PDW',
      );
      expect(dict.matchCanonicalCode('PDW 18 %'), 'PDW');
    });
  });

  group('1f: ionic calcium', () {
    test('is ionized calcium, and total calcium keeps its own row', () {
      final rows = extract(
        'IONIC CALCIUM 1.14 mmol/L 1.13 - 1.33\n'
        'Serum Calcium 9.4 mg/dL 8.8 - 10.6\n',
      );
      expect(rows['CALCIUM_IONIZED']!.valueText, '1.14');
      expect(rows['CALCIUM']!.valueText, '9.4');
    });
  });

  group('2a: a minus sign before the value is kept', () {
    test('negative values read as printed; ranges unchanged', () {
      final rows = extract(
        'Monocytes Percentage -23.5 % 2-10\n'
        'Monocytes - Absolute Count -2467.5 /cu.mm 200-1000\n'
        'Hemoglobin 13.5 g/dL 13-17\n',
      );
      expect(rows['MONOCYTES']!.valueText, '-23.5');
      expect(rows['MONOCYTES']!.valueNumeric, -23.5);
      expect(rows['MONOCYTES']!.refRangeLow, 2);
      expect(rows['MONOCYTES']!.refRangeHigh, 10);
      expect(rows['MONOCYTES_ABS']!.valueText, '-2467.5');
      expect(rows['HEMOGLOBIN']!.valueText, '13.5');
      expect(rows['HEMOGLOBIN']!.refRangeLow, 13);
      final layout = extractLayout(['Monocytes Percentage -23.5 % 2-10']);
      expect(layout['MONOCYTES']!.valueText, '-23.5');
    });

    test('a hyphen after a letter is not a sign', () {
      final rows = extract('TSH-3.2 µIU/mL 0.27-4.20\n');
      expect(rows['TSH']!.valueText, '3.2');
      expect(rows['TSH']!.refRangeLow, 0.27);
    });

    test('a value after "name - " with a space is not negative', () {
      final rows = extract('Haemoglobin - 13.5 g/dL 13.0 - 17.0\n');
      expect(rows['HEMOGLOBIN']!.valueText, '13.5');
    });
  });

  group('2b: two bare numbers before the unit or range mark the value', () {
    test('a stray digit before the value: first kept, marked', () {
      final rows = extract(
        'LYMPHOCYTES 2 20 * 20.0 - 45.0\n'
        'MCHC 3 328 a% 315-365\n',
      );
      expect(rows['LYMPHOCYTES']!.valueText, '2');
      expect(rows['LYMPHOCYTES']!.confidence, lessThan(0.6));
      expect(rows['MCHC']!.valueText, '3');
      expect(rows['MCHC']!.confidence, lessThan(0.6));
      final layout = extractLayout(['LYMPHOCYTES 2 20 * 20.0 - 45.0']);
      expect(layout['LYMPHOCYTES']!.confidence, lessThan(0.6));
    });

    test('result then previous result: the first is kept and marked', () {
      final row = extract('Hemoglobin 13.5 12.9 g/dL 13-17\n')['HEMOGLOBIN']!;
      expect(row.valueText, '13.5');
      expect(row.confidence, lessThan(0.6));
    });

    test('one value, flags and words do not mark it', () {
      final rows = extract(
        'Haemoglobin 11.8 L g/dL 13.0- 17.0 @ Low\n'
        'ESR 28 mm 1st hr 0-15\n'
        'Vitamin B12 245 pg/mL 211 - 911\n'
        'Total Cholesterol 212 H mg/dL < 200\n',
      );
      for (final o in rows.values) {
        expect(o.confidence, greaterThan(0.9), reason: o.canonicalCode);
      }
    });
  });
}
