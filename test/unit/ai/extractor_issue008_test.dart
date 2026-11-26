import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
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
                printedOnly: true,
              )
              .observations)
        o.canonicalCode: o,
    };
  }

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
  group('step 2: ranges as printed', () {
    test('an age band before the range is not the range', () {
      final urea = extract('UREA 11.9 18-60 yrs : 12.85-42.83 mg/dl')['UREA']!;
      expect(urea.valueNumeric, 11.9);
      expect(urea.refRangeRaw, '12.85-42.83');
      expect(urea.refRangeLow, 12.85);
      expect(urea.refRangeHigh, 42.83);
      expect(urea.abnormalFlag, AbnormalFlag.low);

      final creat = extract(
        'CREATININE 0.82 18 - 60 yrs : 0.9 - 1.3 mg/dL',
      )['CREATININE']!;
      expect(creat.valueNumeric, 0.82);
      expect(creat.refRangeRaw, '0.9 - 1.3');

      final alb = extract('ALBUMIN 4.8 20-60yrs : 3.5 - 5.2 g/dL')['ALBUMIN']!;
      expect(alb.refRangeRaw, '3.5 - 5.2');
      expect(alb.abnormalFlag, AbnormalFlag.normal);

      final older = extract(
        'Creatinine 1.1 > 60 years : 0.7 - 1.3 mg/dL',
      )['CREATININE']!;
      expect(older.refRangeRaw, '0.7 - 1.3');
    });

    test('an age bound before an upper limit is not the limit', () {
      final ggt = extract('Gamma GT 18 Children (<12 yrs) : < 30 U/L')['GGT']!;
      expect(ggt.valueNumeric, 18);
      expect(ggt.refRangeRaw, '< 30');
      expect(ggt.refRangeHigh, 30);
    });

    test('rows without an age band are unchanged', () {
      final bun = extract(
        'BLOOD UREA NITROGEN 6 Adult(<60 yrs) : 6 to 20 mg/dL',
      )['BUN']!;
      expect(bun.valueNumeric, 6);
      expect(bun.refRangeRaw, '6 to 20');
      // An age band later on the row does not move the range.
      final a1c = extract(
        'HbA1c 5.4 4.0 - 5.6 % for adults 18-60 yrs',
      )['HBA1C']!;
      expect(a1c.valueNumeric, 5.4);
      expect(a1c.refRangeRaw, '4.0 - 5.6');
      // An age word with no range after it is a misread unit: the photo's
      // "%" read as "Yr".
      final pcv = extract('HEMATOCRIT 46.5 40 - 50 Yr')['PCV']!;
      expect(pcv.refRangeRaw, '40 - 50');
    });

    test('the layout path reads age bands the same way', () {
      final rows = extractLayout(['UREA 11.9 18-60 yrs : 12.85-42.83 mg/dl']);
      expect(rows['UREA']!.refRangeRaw, '12.85-42.83');
    });

    test('a draft is not flagged against an age band', () {
      final d = drafts(
        'CREATININE 0.82 18 - 60 yrs : 0.9 - 1.3 mg/dL\n',
      )['CREATININE']!;
      expect(d.refText, '0.9 - 1.3');
      expect(d.check, isNull);
    });

    test('"<1-2" is an upper limit of 2, printed as it is', () {
      final o = extract('BASOPHILS 00 <1-2 %')['BASOPHILS']!;
      expect(o.valueNumeric, 0);
      expect(o.refRangeRaw, '<1-2');
      expect(o.refRangeLow, 0);
      expect(o.refRangeHigh, 2);
      expect(o.abnormalFlag, AbnormalFlag.normal);
      final d = drafts('BASOPHILS 00 <1-2 %\n')['BASOPHILS']!;
      expect(d.refText, '<1-2');
      expect(d.check, isNull);
    });

    test('DraftResult.parseRange reads "<a-b" as an upper limit of b', () {
      expect(DraftResult.parseRange('<1-2'), (null, 2.0));
      expect(DraftResult.parseRange('< 1 - 2'), (null, 2.0));
      expect(DraftResult.parseRange('<= 0.5 - 1.0'), (null, 1.0));
      expect(DraftResult.parseRange('< 5'), (null, 5.0));
      expect(DraftResult.parseRange('1-2'), (1.0, 2.0));
    });
  });
  group('step 3: rows that are not results', () {
    const nlrRunner =
        'sid and NLR = 3.3, 46.1% COVID-19 patients with mild disease might '
        'become severe. By contrast, when age < 49.5 years old and NLR <';
    const nlrSynthetic =
        'In patients aged 50 years or more and NLR = 3.3, 46.1% of patients '
        'with mild disease became severe. By contrast, when NLR < 3.3 the '
        'risk stayed low.';
    const crpMcv =
        'A CRP above 10 mg/L with an MCV under 80 fL points to the anaemia of '
        'chronic disease; repeat both tests after 6 weeks.';
    const reference =
        'role of NLR, d-NLR and PLR in COVIO-19 patients A.-P, Yang, et al. '
        'International Immunopharmacology 84 (2020) 106504';

    test('an interpretation paragraph gives no row', () {
      for (final line in [nlrRunner, nlrSynthetic, crpMcv, reference]) {
        expect(LocalDocumentExtractor.isProse(line), isTrue, reason: line);
        expect(extract(line), isEmpty, reason: line);
        expect(extractLayout([line]), isEmpty, reason: line);
      }
    });

    test('result rows are not prose', () {
      for (final line in [
        'LDL Cholesterol 141 mg/dL Optimal: <100 Near optimal: 100-129 '
            'Borderline high: 130-159',
        'BLOOD UREA NITROGEN 6 Adult(<60 yrs) : 6 to 20 mg/dL',
        'Hemoglobin 13.5 g/dL Ref. Range 13.0 - 17.0',
        'ALANINE AMINOTRANSFERASE (ALT/SGPT) 12 Adults : < 45 U/L',
      ]) {
        expect(LocalDocumentExtractor.isProse(line), isFalse, reason: line);
      }
      expect(
        extract('Hemoglobin = 13.5 g/dL')['HEMOGLOBIN']!.valueNumeric,
        13.5,
      );
    });

    test('a paragraph is never joined as a bare name\'s value', () {
      final rows = extract(
        'UREA\n'
        'Values above 40 mg/dL are seen in kidney disease, dehydration, high '
        'protein intake and with some drugs.\n',
      );
      expect(rows['UREA'], isNull);
    });

    test('a number glued to letters is not a value', () {
      expect(extract("LIVER FUNCTION TEST WITH GGT, SERUM ' : 7d"), isEmpty);
    });

    test('a panel title with a stray digit leaves the real row its test', () {
      const lines = [
        "LIVER FUNCTION TEST WITH GGT, SERUM ' : 7d",
        'Test Result Unit Reference Range',
        'GAMMA GLUTAMYL TRANSFERASE (GGT) 48 U/L < 60',
      ];
      final ggt = extract(lines.join('\n'))['GGT']!;
      expect(ggt.valueNumeric, 48);
      expect(ggt.rawTestName, 'GAMMA GLUTAMYL TRANSFERASE (GGT)');
      expect(ggt.refRangeRaw, '< 60');
      expect(extractLayout(lines)['GGT']!.valueNumeric, 48);
    });

    test('a value glued to its unit or flag still reads', () {
      expect(
        extract('Hemoglobin 14.2H 13.0 - 17.0')['HEMOGLOBIN']!.valueNumeric,
        14.2,
      );
      expect(
        extract('Creatinine 8.1mg/dl 0.6 - 1.2')['CREATININE']!.valueNumeric,
        8.1,
      );
      expect(extract('MPV 7.8fL 6.8 - 10.9')['MPV']!.valueNumeric, 7.8);
      // An OCR'd unit with a slash: the row is not lost.
      expect(
        extract('CREATININE 0.82mg/dt 0.9 - 1.3')['CREATININE']!.valueNumeric,
        0.82,
      );
      // "1st" is not the value.
      expect(extract('ESR 1st hour 12 mm/hr 0 - 20')['ESR']!.valueNumeric, 12);
    });
  });
  group('step 4: names wrapped onto the next line', () {
    const mch = 'MEAN CORPUSCULAR HEMOGLOBIN (MCH) 29.8 27.0 - 32.0 pg';
    const mchcRow = 'MEAN CORPUSCULAR HEMOGLOBIN 30.6 Low 31.5 - 34.5 g/dL';
    const mchcRest = 'CONCENTRATION (MCHC)';

    void expectMchc(Map<String, ObservationEntry> rows) {
      final o = rows['MCHC']!;
      expect(o.valueNumeric, 30.6);
      expect(o.rawTestName, 'MEAN CORPUSCULAR HEMOGLOBIN CONCENTRATION (MCHC)');
      expect(o.refRangeRaw, '31.5 - 34.5');
    }

    test('MCHC wrapped after an MCH row gets its own row', () {
      final rows = extract('$mch\n$mchcRow\n$mchcRest\n');
      expect(rows['MCH']!.valueNumeric, 29.8);
      expectMchc(rows);
      final layout = extractLayout([mch, mchcRow, mchcRest]);
      expect(layout['MCH']!.valueNumeric, 29.8);
      expectMchc(layout);
    });

    test('a blank line between the row and the rest of its name', () {
      final rows = extract('$mch\n\n$mchcRow\n\n$mchcRest\n');
      expect(rows['MCH']!.valueNumeric, 29.8);
      expectMchc(rows);
    });

    test('the wrapped row belongs to MCHC even before MCH is read', () {
      final rows = extract('$mchcRow\n$mchcRest\n');
      expectMchc(rows);
      expect(rows['MCH'], isNull);
    });

    test('a bracketed abbreviation completes the same test\'s name', () {
      const lines = [
        'ASPARTATE AMINOTRANSFERASE 18 Adults : < 40 U/L',
        '(AST/SGOT)',
        'ALANINE AMINOTRANSFERASE (ALT/SGPT) 12 Adults : < 45 U/L',
      ];
      for (final rows in [extract(lines.join('\n')), extractLayout(lines)]) {
        final ast = rows['SGOT_AST']!;
        expect(ast.valueNumeric, 18);
        expect(ast.rawTestName, 'ASPARTATE AMINOTRANSFERASE (AST/SGOT)');
        expect(ast.refRangeRaw, '< 40');
        expect(rows['SGPT_ALT']!.valueNumeric, 12);
      }
    });

    test('a method line or another bracket never joins a name', () {
      final bili = extract(
        'BILIRUBIN, TOTAL 0.6 < 1.2 mg/dL\nMETHOD : DIAZO METHOD\n',
      )['BILI_TOTAL']!;
      expect(bili.valueNumeric, 0.6);
      expect(bili.rawTestName, isNot(contains('METHOD')));
      expect(
        extract(
          'ASPARTATE AMINOTRANSFERASE 18 U/L\n(Serum)\n',
        )['SGOT_AST']!.rawTestName,
        'ASPARTATE AMINOTRANSFERASE',
      );
    });

    test('a test name wholly on the next line is not a wrap', () {
      final rows = extract(
        'HEMOGLOBIN 13.1 12.0 - 15.0 g/dL\nRBC COUNT\n4.62 3.8 - 4.8 mil/cumm\n',
      );
      expect(rows['HEMOGLOBIN']!.valueNumeric, 13.1);
      expect(rows['HEMOGLOBIN']!.rawTestName, 'HEMOGLOBIN');
      expect(rows['RBC_COUNT']!.valueNumeric, 4.62);
    });
  });
  group('step 5: ESR unit and a value on the next line', () {
    test('ESR hour units read as mm/hr', () {
      for (final unit in [
        'mm at 1 hr',
        'mm at 1 Ar',
        'mm/1st hr',
        'mm in 1st hour',
        'mm/hour',
        'mm 1st hr',
        'mm/hr',
      ]) {
        expect(dict.standardizeUnit(unit), 'mm/hr', reason: unit);
        expect(LocalDocumentExtractor.printedUnits('ESR 12 0-20 $unit'), [
          unit,
        ], reason: unit);
      }
    });

    test('ESR with its value on the same line', () {
      final o = extract('SEDIMENTATION RATE (ESR) 12 0-20 mm at 1 hr')['ESR']!;
      expect(o.valueNumeric, 12);
      expect(o.unit, 'mm/hr');
      expect(o.refRangeRaw, '0-20');
    });

    test('ESR with its value on the next non-blank line', () {
      final o = extract(
        'SEDIMENTATION RATE (ESR) 0-14 mm at 1 Ar\n\n06\n\nInterpretation(s)\n',
      )['ESR']!;
      expect(o.valueText, '06');
      expect(o.unit, 'mm/hr');
      expect(o.refRangeRaw, '0-14');
      final layout = extractLayout([
        'SEDIMENTATION RATE (ESR) 0-14 mm at 1 hr',
        '06',
      ])['ESR']!;
      expect(layout.valueText, '06');
      final d = drafts(
        'SEDIMENTATION RATE (ESR) 0-14 mm at 1 Ar\n\n06\n',
      )['ESR']!;
      expect(d.valueText, '06');
      expect(d.unit, 'mm/hr');
      expect(d.refText, '0-14');
    });

    test('a name and range row never takes another test\'s row', () {
      final rows = extract('ESR 0-20 mm/hr\nHEMOGLOBIN 13.5 g/dL\n');
      expect(rows['ESR'], isNull);
      expect(rows['HEMOGLOBIN']!.valueNumeric, 13.5);
      // Nor a line with more than a value on it.
      expect(extract('ESR 0-20 mm/hr\n\n12 14\n')['ESR'], isNull);
    });
  });
  group('step 6: OCR count units and name junk', () {
    test('a count unit with µ read as p', () {
      const cases = {
        'RED BLOOD CELL COUNT 4.92 4.5 - 5.5 mil/pL': (
          'RBC_COUNT',
          'million/μL',
        ),
        'RBC COUNT 4.92 4.5 - 5.5 mill/pL': ('RBC_COUNT', 'million/μL'),
        'WHITE BLOOD CELL COUNT 8.50 4.0 - 10.0 thou/pl': (
          'WBC_COUNT',
          '10³/μL',
        ),
        'PLATELET COUNT 262 150 - 410 thou/pL': ('PLATELET_COUNT', '10³/μL'),
        'PLATELET COUNT 2.45 1.5 - 4.1 lakh/pL': ('PLATELET_COUNT', 'lakh/μL'),
        'PLATELET COUNT 2.45 1.5 - 4.1 lac/pL': ('PLATELET_COUNT', 'lakh/μL'),
        'ABSOLUTE LYMPHOCYTE COUNT 1850 1000 - 3000 cells/pL': (
          'LYMPHOCYTES_ABS',
          '/μL',
        ),
      };
      for (final MapEntry(key: line, value: (code, unit)) in cases.entries) {
        expect(extract(line)[code]!.unit, unit, reason: line);
        expect(drafts('$line\n')[code]!.unit, unit, reason: line);
      }
    });

    test('a bare /pL, or one glued to digits, is not read', () {
      expect(
        extract(
          'ABSOLUTE MONOCYTE COUNT 0.42 0.2 - 1.0 103/pL',
        )['MONOCYTES_ABS']!.unit,
        '',
      );
      expect(
        extract(
          'ABSOLUTE MONOCYTE COUNT 420 200 - 1000 /pL',
        )['MONOCYTES_ABS']!.unit,
        '',
      );
      expect(dict.standardizeUnit('/pL'), '/pL');
    });

    test('a lone letter glued to a symbol in front of a name is junk', () {
      final ua = extract('n% URIC ACID 6.1 3.4 - 7.0 mg/dL')['URIC_ACID']!;
      expect(ua.rawTestName, 'URIC ACID');
      expect(ua.valueNumeric, 6.1);
      expect(
        extract(
          'a| HEMOGLOBIN 13.5 13.0 - 17.0 g/dL',
        )['HEMOGLOBIN']!.rawTestName,
        'HEMOGLOBIN',
      );
      // "%" alone is part of the name; the cleaned name leads to its test.
      final d = drafts('n% URIC ACID 6.1 3.4 - 7.0 mg/dL\n')['URIC_ACID']!;
      expect(d.testName, 'URIC ACID');
    });
  });
}
