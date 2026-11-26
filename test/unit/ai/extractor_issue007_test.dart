import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';
import 'package:swaiva_app/features/extraction/domain/on_device_drafts.dart';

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

  group('3a: power-of-ten units keep their scale', () {
    test('units are read whole, not as the trailing /µL', () {
      final rows = extract(
        'Total Red Blood Cell (RBC) 5.5 10°6 /uL 4.0-5.40\n'
        'WBC Count 7.20 10^3/µL 4.0- 11.0\n'
        'Basophils - Absolute Count 105 10*3cells/uL 0-0.2\n'
        'Platelet Count 4.55 10^5/µL 1.50 - 4.50\n'
        'Absolute Neutrophil Count 4.2 10^9 /L 2.0 - 7.0\n'
        'MCV 88 fL 83-101\n',
      );
      expect(rows['RBC_COUNT']!.unit, 'million/μL');
      expect(rows['WBC_COUNT']!.unit, '10³/μL');
      expect(rows['BASOPHILS_ABS']!.unit, '10³/μL');
      expect(rows['PLATELET_COUNT']!.unit, 'lakh/μL');
      expect(rows['NEUTROPHILS_ABS']!.unit, '10⁹/L');
      expect(rows['RBC_COUNT']!.valueText, '5.5');
      expect(rows['NEUTROPHILS_ABS']!.valueText, '4.2');
      for (final o in rows.values) {
        expect(o.confidence, greaterThan(0.9), reason: o.canonicalCode);
      }
    });

    test('standardizeUnit maps the spellings', () {
      const cases = {
        '10^6/µL': 'million/μL',
        '10°6 /uL': 'million/μL',
        'x10⁶/µL': 'million/μL',
        '10°6 /pL': 'million/μL',
        '10^6/cumm': 'million/μL',
        '10^3/µL': '10³/μL',
        '10³/µL': '10³/μL',
        '10*3cells/uL': '10³/μL',
        '10^3 cells/µL': '10³/μL',
        'thou/µl': '10³/μL',
        '10^5/µL': 'lakh/μL',
        '10^9/L': '10⁹/L',
        '10 ^ 9 / L': '10⁹/L',
        'mil/cu.mm': 'million/μL',
        'mill/cumm': 'million/μL',
        'mill/cu mm': 'million/μL',
        'million/cu.mm': 'million/μL',
        'cell/cu.mm': '/μL',
        'cells/cu.mm': '/μL',
        '/cu.mm': '/μL',
        '/cu mm': '/μL',
        'cumm': '/μL',
        'lac/cmm': 'lakh/μL',
        'lacs/cmm': 'lakh/μL',
        'lakh/cmm': 'lakh/μL',
        'gms/dl': 'g/dL',
        'g%': 'g/dL',
        'kUA/L': 'kUA/L',
      };
      for (final MapEntry(key: raw, value: unit) in cases.entries) {
        expect(dict.standardizeUnit(raw), unit, reason: raw);
      }
    });
  });

  group('3b: count and mass spellings', () {
    // Through drafts: the extractor itself falls back to the dictionary's
    // unit when it reads none, drafts keep only a printed one.
    Map<String, String> draftUnits(String text) => {
      for (final d in OnDeviceDrafts.fromText(text, extractor))
        d.testName: d.unit,
    };

    test('are read as units', () {
      final units = draftUnits(
        'RBC Count 3.8 mil/cu.mm 3.8-4.8\n'
        'Total WBC Count 4500 cell/cu.mm 4000 - 10000\n'
        'Platelet Count 1400000 H lac/cmm 150000 - 450000\n'
        'Haemoglobin 14 gms/dl 12.0 - 17.0\n'
        'MCHC 32.8 g% 31.5 - 36.5\n'
        'Absolute Neutrophil Count 6856.5 /cu.mm 2000-7000\n',
      );
      expect(units, {
        'RBC Count': 'million/μL',
        'Total WBC Count': '/μL',
        'Platelet Count': 'lakh/μL',
        'Haemoglobin': 'g/dL',
        'MCHC': 'g/dL',
        'Absolute Neutrophil Count': '/μL',
      });
    });

    test('a bare cumm after the range is the unit of a count', () {
      final units = draftUnits(
        'Total WBC count 9000 4000-11000 cumm\n'
        'Total RBC count 5.2 4.5-5.5 mill/cumm\n',
      );
      expect(units, {
        'Total WBC count': '/μL',
        'Total RBC count': 'million/μL',
      });
    });

    test('a slash unit glued to other digits is not read', () {
      // OCR lost the caret: "1045/uL" is 10^5/µL. Reading "/uL" would put
      // the count off by 10^5, so the unit is left for the person.
      final units = draftUnits(
        'WBC Count 7.20 1043/pL 4.0- 11.0\n'
        'Platelet Count | 4.55 T | 1045/uL | 1.50 - 4.50\n',
      );
      expect(units, {'WBC Count': '', 'Platelet Count': ''});
    });

    test('a draft never shows a unit read on another row', () {
      // OCR lost the caret in "10^9 /L"; the extractor fills in the
      // dictionary's /μL for its own flow, and /μL is printed on the next
      // row (/cu.mm), so a page-wide check would let it through.
      const text =
          'Total WBC Count 10500 109 /L 4000-11000\n'
          'Absolute Neutrophil Count 6856.5 /cu.mm 2000-7000\n'
          'Albumin / Globulin Ratio 1.32 ratio 0.9-2\n'
          'BUN / Creatinine Ratio 3.07\n';
      expect(
        {
          for (final d in OnDeviceDrafts.fromText(text, extractor))
            DraftSaver.codeFor(dict, d.testName): d.unit,
        },
        {
          'WBC_COUNT': '',
          'NEUTROPHILS_ABS': '/μL',
          'AG_RATIO': 'ratio',
          'BUN_CREAT_RATIO': '',
        },
      );
      // The flagship path still fills in the dictionary unit.
      expect(extract(text)['WBC_COUNT']!.unit, '/μL');
      final printed = extractor
          .extractFromText(docId: 'd', rawText: text, printedOnly: true)
          .observations;
      expect(
        printed.firstWhere((o) => o.canonicalCode == 'WBC_COUNT').unit,
        '',
      );
    });

    test('power-of-ten and thou units are kept in drafts', () {
      final units = draftUnits(
        'Total RBC Count 5.1 10^6 /µL 4.5 - 5.5\n'
        'RBC Count 4.4 mill/cu mm 4.1 - 5.1\n'
        'Platelet Count 350 thou/µl 150 - 410\n'
        'Absolute Neutrophil Count 4.2 10^9/L 2.0 - 7.0\n',
      );
      expect(units['Total RBC Count'], 'million/μL');
      expect(units['Platelet Count'], '10³/μL');
      expect(units['Absolute Neutrophil Count'], '10⁹/L');
    });
  });

  group('3c: interpretation bands are not ranges', () {
    test('a row that prints only bands has no printed range', () {
      final rows = extract(
        'HDL Cholesterol 40 40-59 - Borderline High mg/dl\n'
        'LDL Cholesterol 141 mg/dL Optimal: <100 Near optimal: 100-129 '
        'Borderline high: 130-159\n'
        'Triglycerides 180 mg/dL Normal: <150 Borderline High: 150-199 '
        'High: 200-499\n'
        'Vitamin D (25-OH) 18.5 ng/mL Deficient: <20 Insufficient: 20-30 '
        'Sufficient: 30-100\n'
        'HbA1c 6.1 % Normal: <5.7 Prediabetes: 5.7-6.4 Diabetes: >=6.5\n',
      );
      for (final code in [
        'CHOL_HDL',
        'CHOL_LDL',
        'TRIGLYCERIDES',
        'VIT_D_25OH',
        'HBA1C',
      ]) {
        expect(rows[code]!.refRangeRaw, isNull, reason: code);
      }
      expect(rows['CHOL_HDL']!.valueText, '40');
      expect(rows['VIT_D_25OH']!.valueText, '18.5');
      // The flagship path still falls back to the dictionary's range.
      expect(
        rows['CHOL_HDL']!.refRangeLow,
        dict.getDefinition('CHOL_HDL')!.refLow,
      );
    });

    test('a status flag next to a real range does not make it a band', () {
      final rows = extract(
        'Hemoglobin (Hb) 12.5 Low 13.0-17.0 g/dL\n'
        'SGPT (ALT) 68 U/L 0-41 High\n'
        'Neutrophils 57.2 % 40-75 @ Normal\n'
        'Total Cholesterol 212 mg/dL 0 - 200 Desirable: <200 '
        'Borderline: 200-239\n',
      );
      expect(rows['HEMOGLOBIN']!.refRangeRaw, '13.0-17.0');
      expect(rows['SGPT_ALT']!.refRangeRaw, '0-41');
      expect(rows['NEUTROPHILS']!.refRangeRaw, '40-75');
      expect(rows['CHOL_TOTAL']!.refRangeRaw, '0 - 200');
    });
  });

  group('6: OCR junk in front of the test name is dropped', () {
    const junk = {
      '© Mean Corpuscular Volume 88.4 fL 83 - 101': (
        'MCV',
        'Mean Corpuscular Volume',
      ),
      '[sm Packed Cell Volume (PCV) 41.2 % 40 - 50': (
        'PCV',
        'Packed Cell Volume (PCV)',
      ),
      'a Mean Corpuscular Hemoglobin (MCH) 29.1 pg 27 - 32': (
        'MCH',
        'Mean Corpuscular Hemoglobin (MCH)',
      ),
      '| MCHC 33.0 g/dL 31.5 - 34.5': ('MCHC', 'MCHC'),
      'ro) Red Cell Distribution Width (RDW-CV) 13.1 % 11.6 - 14.0': (
        'RDW_CV',
        'Red Cell Distribution Width (RDW-CV)',
      ),
      '/MCH 29.1 pg 27 - 32': ('MCH', 'MCH'),
      '"ESR 12 mm/hr 0 - 20': ('ESR', 'ESR'),
      '\\ SERUM CALCIUM 9.4 mg/dL 8.5 - 10.5': ('CALCIUM', 'SERUM CALCIUM'),
      '‘WBC COUNT 7600 /cumm 4000 - 11000': ('WBC_COUNT', 'WBC COUNT'),
    };

    test('text path', () {
      junk.forEach((line, want) {
        final rows = extract('$line\n');
        expect(rows[want.$1]?.rawTestName, want.$2, reason: line);
      });
    });

    test('layout path', () {
      junk.forEach((line, want) {
        final rows = extractLayout([line]);
        expect(rows[want.$1]?.rawTestName, want.$2, reason: line);
      });
    });

    test('the cleaned name still leads back to its test (D-044)', () {
      junk.forEach((line, want) {
        final name = extract('$line\n')[want.$1]!.rawTestName;
        expect(DraftSaver.codeFor(dict, name), want.$1, reason: name);
      });
    });

    test('real words and marks that belong to the name stay', () {
      final rows = extract(
        'Total Red Blood Cell (RBC) 4.8 10^6/µL 4.5 - 5.5\n'
        '% Transferrin Saturation 32 % 20 - 50\n'
        'Serum Creatinine 0.9 mg/dL 0.7 - 1.3\n'
        'PCV (Haematocrit) 38.4 % 40 - 50\n',
      );
      expect(rows['RBC_COUNT']!.rawTestName, 'Total Red Blood Cell (RBC)');
      expect(rows['TRANSFERRIN_SAT']!.rawTestName, '% Transferrin Saturation');
      expect(rows['CREATININE']!.rawTestName, 'Serum Creatinine');
      expect(rows['PCV']!.rawTestName, 'PCV (Haematocrit)');
    });

    test('only junk before the first real word is dropped', () {
      final rows = extract('| Total | Cholesterol 212 mg/dL 0 - 200\n');
      expect(rows['CHOL_TOTAL']?.rawTestName, isNot(startsWith('|')));
    });
  });
}
