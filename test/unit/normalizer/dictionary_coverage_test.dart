import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';

/// Dictionary 1.1.0 (issue 001, D-043): the common tests that were missing,
/// and rows that used to be filed under the wrong test.
void main() {
  final raw = File('assets/data/biomarker_dictionary.json').readAsStringSync();
  final json = jsonDecode(raw) as Map<String, dynamic>;
  final entries = (json['biomarkers'] as List).cast<Map<String, dynamic>>();
  final dict = BiomarkerDictionary.fromJsonString(raw);

  // Same cleaning as BiomarkerDictionary._cleanString.
  String clean(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  group('integrity', () {
    test('codes are unique', () {
      final codes = entries.map((e) => e['code']).toList();
      expect(codes.toSet().length, codes.length);
    });

    test('no alias, name or code belongs to two tests', () {
      final owner = <String, String>{};
      final clashes = <String>[];
      for (final e in entries) {
        final code = e['code'] as String;
        for (final a in [
          ...(e['aliases'] as List),
          ...(e['exact_aliases'] as List? ?? const []),
          e['name'],
          code,
        ]) {
          final k = clean(a as String);
          final prev = owner.putIfAbsent(k, () => code);
          if (prev != code) clashes.add('"$k": $prev / $code');
        }
      }
      expect(clashes, isEmpty);
    });

    test('every test has a name, category, unit and description', () {
      for (final e in entries) {
        for (final f in ['name', 'category', 'canonical_unit', 'description']) {
          expect(
            (e[f] as String).trim(),
            isNotEmpty,
            reason: '${e['code']} $f',
          );
        }
        final lo = e['ref_low'] as num?, hi = e['ref_high'] as num?;
        if (lo != null && hi != null) {
          expect(lo <= hi, isTrue, reason: '${e['code']} range');
        }
      }
    });
  });

  group('printed row names resolve to the right test', () {
    const newTests = {
      'Absolute Neutrophil Count': 'NEUTROPHILS_ABS',
      'ANC': 'NEUTROPHILS_ABS',
      'Neutrophils Absolute': 'NEUTROPHILS_ABS',
      'Absolute Lymphocyte Count': 'LYMPHOCYTES_ABS',
      'Absolute Eosinophil Count': 'EOSINOPHILS_ABS',
      'AEC': 'EOSINOPHILS_ABS',
      'Absolute Monocyte Count': 'MONOCYTES_ABS',
      'Absolute Basophil Count': 'BASOPHILS_ABS',
      'MPV': 'MPV',
      'Mean Platelet Volume': 'MPV',
      'PDW': 'PDW',
      'Estimated Average Glucose': 'EAG',
      'eAG': 'EAG',
      'Mean Blood Glucose': 'EAG',
      'Magnesium': 'MAGNESIUM',
      'Serum Bicarbonate': 'BICARBONATE',
      'LDH': 'LDH',
      'Lactate Dehydrogenase': 'LDH',
      'Amylase': 'AMYLASE',
      'Lipase': 'LIPASE',
      'Lipoprotein (a)': 'LPA',
      'Apolipoprotein A1': 'APO_A1',
      'Apolipoprotein B': 'APO_B',
      'Apo B / Apo A1 Ratio': 'APO_B_A1_RATIO',
      'UACR': 'UACR',
      'Folic Acid': 'FOLATE',
      'Serum Folate': 'FOLATE',
      'Prolactin': 'PROLACTIN',
      'Testosterone Total': 'TESTOSTERONE_TOTAL',
      'Free Testosterone': 'TESTOSTERONE_FREE',
      'Cortisol (Morning)': 'CORTISOL',
      'FSH': 'FSH',
      'Luteinizing Hormone': 'LH',
      'Estradiol': 'ESTRADIOL',
      'PTH Intact': 'PTH',
      'CPK': 'CPK',
      'Creatine Kinase': 'CPK',
      'UIBC': 'UIBC',
      'Transferrin': 'TRANSFERRIN',
    };
    // Rows that the 1.0.0 dictionary filed under another test.
    const misfiledBefore = {
      'RDW-SD': 'RDW_SD', // was RDW_CV
      'BUN/Creatinine Ratio': 'BUN_CREAT_RATIO', // was CREATININE
      'Urea / Creatinine Ratio': 'UREA_CREAT_RATIO', // was CREATININE
      'Ionized Calcium': 'CALCIUM_IONIZED', // was CALCIUM
      'Urine Microalbumin': 'MICROALBUMIN_URINE', // was ALBUMIN
      'Urine Albumin Creatinine Ratio': 'UACR', // was CREATININE
    };
    // Rows that must keep resolving as before.
    const unchanged = {
      'Neutrophils': 'NEUTROPHILS',
      'Lymphocytes %': 'LYMPHOCYTES',
      'RDW-CV': 'RDW_CV',
      'RDW': 'RDW_CV',
      'Serum Creatinine': 'CREATININE',
      'Serum Calcium': 'CALCIUM',
      'Albumin': 'ALBUMIN',
      'A/G Ratio': 'AG_RATIO',
      'Transferrin Saturation': 'TRANSFERRIN_SAT',
      '% Transferrin Sat': 'TRANSFERRIN_SAT',
      'Total Iron Binding Capacity': 'TIBC',
      'Serum Iron': 'IRON_SERUM',
      'Fasting Blood Sugar': 'GLU_FASTING',
      'HbA1c': 'HBA1C',
      'Platelet Count': 'PLATELET_COUNT',
      'LDL Cholesterol': 'CHOL_LDL',
      'HDL Cholesterol': 'CHOL_HDL',
      'TSH': 'TSH',
      'Fasting Insulin': 'INSULIN_FASTING',
      'Blood Urea Nitrogen': 'BUN',
    };

    for (final table in [newTests, misfiledBefore, unchanged]) {
      table.forEach((printed, code) {
        test('"$printed" -> $code', () {
          // As a report row: name, value and unit on one line.
          expect(dict.matchCanonicalCode('$printed 12.3 units'), code);
        });
      });
    }
  });

  test('everyday questions still name no test (Ask routing unchanged)', () {
    const sentences = [
      'Can you help a friend understand this report?',
      'How do I prepare for my doctor visit?',
      'Show me everything that changed since last year',
      'Why do I feel tired in the afternoon?',
      'Is it safe to exercise every day?',
      'What should I eat before a blood test?',
      'Explain how sleep affects health',
      'Thanks, that was useful',
      'Is my report normal overall?',
    ];
    for (final s in sentences) {
      expect(dict.matchCanonicalCode(s), isNull, reason: s);
    }
  });

  test('known limit: "lipoprotein a…" in a question resolves to Lp(a)', () {
    // The fallback substring match (aliases of 4+ characters) sees
    // "lipoprotein a" inside "lipoprotein and". Accepted in D-043: such a
    // question gets a labelled general answer about Lp(a).
    expect(dict.matchCanonicalCode('What do lipoprotein and fat mean?'), 'LPA');
  });

  group('issue 007: rows filed under another test (plan 002)', () {
    const cases = {
      'IMMUNOGLOBULIN IgE, SERUM': 'IGE_TOTAL',
      'Total IgE': 'IGE_TOTAL',
      'Serum IgE': 'IGE_TOTAL',
      'Globulin': 'GLOBULIN',
      'Serum Globulin': 'GLOBULIN',
      'IONIC CALCIUM': 'CALCIUM_IONIZED',
      'Ionized Calcium': 'CALCIUM_IONIZED',
      'Serum Calcium': 'CALCIUM',
      'PDW-CV': 'PDW_CV',
      'PDW (CV)': 'PDW_CV',
      'PDW-SD': 'PDW_SD',
      'PDW': 'PDW',
      'Platelet Distribution Width': 'PDW',
    };
    for (final MapEntry(key: printed, value: code) in cases.entries) {
      test('"$printed" -> $code', () {
        expect(dict.matchCanonicalCode(printed), code);
      });
    }

    test('a word left after cleaning a symbol alias is not a test name', () {
      // "sat %" cleans to "sat"; it matched any line with the word "sat",
      // and an age became Transferrin Saturation 33 %.
      expect(
        dict.matchCanonicalCode('Received Date : 1:36 AM rate sat'),
        isNull,
      );
      expect(dict.matchCanonicalCode('Sat %'), 'TRANSFERRIN_SAT');
    });
  });

  group('dictionary 1.2.0 (issue 007, plan 002 step 4)', () {
    test('version is 1.2.0', () {
      expect(json['version'], '1.2.0');
    });

    const cases = {
      'Total Leucocytes Count': 'WBC_COUNT',
      'Total Leucocyte Count': 'WBC_COUNT',
      'Leucocyte Count': 'WBC_COUNT',
      'Total Leukocytes Count': 'WBC_COUNT',
      'Neutrophil': 'NEUTROPHILS',
      'Neutrophil Percentage': 'NEUTROPHILS',
      'Neutrophil %': 'NEUTROPHILS',
      'Lymphocyte Percentage': 'LYMPHOCYTES',
      'Lymphocyte': 'LYMPHOCYTES',
      'Monocyte %': 'MONOCYTES',
      'Monocyte Percentage': 'MONOCYTES',
      'Eosinophil': 'EOSINOPHILS',
      'Eosinophil Percentage': 'EOSINOPHILS',
      'Basophil Percentage': 'BASOPHILS',
      'Basophil %': 'BASOPHILS',
      'Neutrophil - Absolute Count': 'NEUTROPHILS_ABS',
      'Lymphocyte - Absolute Count': 'LYMPHOCYTES_ABS',
      'Eosinophils - Absolute Count': 'EOSINOPHILS_ABS',
      'Monocytes - Absolute Count': 'MONOCYTES_ABS',
      'Basophils - Absolute Count': 'BASOPHILS_ABS',
      'Neutrophil Count': 'NEUTROPHILS_ABS',
      'Total Eosinophil Count': 'EOSINOPHILS_ABS',
      'Neutrophil/Lymphocyte Ratio (NLR)': 'NLR',
      'Platelet Lymphocyte Ratio': 'PLR',
      'Plateletcrit (PCT)': 'PCT',
      'Platelet Haematocrit (PCT)': 'PCT',
      'Platelet Hematocrit': 'PCT',
      'PCT': 'PCT',
      'P-LCR': 'P_LCR',
      'P-LCC': 'P_LCC',
      'Platelet Large Cell Ratio': 'P_LCR',
      'Blood Sugar Random': 'GLU_RANDOM',
      'Blood Sugar (Random)': 'GLU_RANDOM',
      'Glucose Random': 'GLU_RANDOM',
    };
    for (final MapEntry(key: printed, value: code) in cases.entries) {
      test('"$printed" -> $code', () {
        expect(dict.matchCanonicalCode(printed), code);
      });
    }

    test('bare PCT matches only a cell that holds nothing else', () {
      // In biochemistry PCT is procalcitonin, which is not in the dictionary.
      expect(dict.matchCanonicalCode('Procalcitonin (PCT) 0.3 ng/mL'), isNull);
      expect(dict.matchCanonicalCode('PCT 2 H % 0.17-0.35'), isNull);
    });

    test('new tests have no default range (method-dependent)', () {
      for (final code in [
        'PCT',
        'P_LCR',
        'P_LCC',
        'PDW_CV',
        'PDW_SD',
        'IGE_TOTAL',
        'NLR',
        'PLR',
      ]) {
        final d = dict.getDefinition(code)!;
        expect((d.refLow, d.refHigh), (null, null), reason: code);
      }
    });

    test('a CBC printed like the field-test haemogram', () {
      const text =
          'Total Leucocytes Count 10500 10^9 /L 4000-11000\n'
          'Neutrophil Percentage 65.3 % 40-75\n'
          'Lymphocyte Percentage 55.2 % 16-44\n'
          'Eosinophils Percentage 3 % 0-7\n'
          'Monocytes Percentage -23.5 % 2-10\n'
          'Basophils Percentage 1 % 0-1\n'
          'Neutrophil - Absolute Count 6856.5 /cu.mm 2000-7000\n'
          'Lymphocyte - Absolute Count 5796 /cu.mm 1800-4200\n'
          'Eosinophils - Absolute Count 315 /cu.mm 20-500\n'
          'Monocytes - Absolute Count -2467.5 /cu.mm 200-1000\n'
          'Basophils - Absolute Count 105 10*3cells/uL 0-0.2\n'
          'Plateletcrit (PCT) 0.32 % 0.12 - 0.37\n';
      final rows = LocalDocumentExtractor(dictionary: dict)
          .extractFromText(docId: 'd', rawText: text)
          .observations;
      expect(
        {for (final o in rows) o.canonicalCode: o.valueText},
        {
          'WBC_COUNT': '10500',
          'NEUTROPHILS': '65.3',
          'LYMPHOCYTES': '55.2',
          'EOSINOPHILS': '3',
          'MONOCYTES': '-23.5',
          'BASOPHILS': '1',
          'NEUTROPHILS_ABS': '6856.5',
          'LYMPHOCYTES_ABS': '5796',
          'EOSINOPHILS_ABS': '315',
          'MONOCYTES_ABS': '-2467.5',
          'BASOPHILS_ABS': '105',
          'PCT': '0.32',
        },
      );
    });
  });

  test('a CBC with absolute counts keeps percent and count apart', () {
    const text =
        'Complete Blood Count\n'
        'Neutrophils 62 % 40-75\n'
        'Lymphocytes 30 % 20-40\n'
        'Absolute Neutrophil Count 4340 /cumm 2000-7000\n'
        'Absolute Lymphocyte Count 2100 /cumm 1000-3000\n'
        'RDW-CV 13.1 % 11.5-14.5\n'
        'RDW-SD 42.0 fL 39-46\n'
        'MPV 9.8 fL 7.5-11.5\n';
    final rows = LocalDocumentExtractor(dictionary: dict)
        .extractFromText(docId: 'd', rawText: text)
        .observations;
    final byCode = {for (final o in rows) o.canonicalCode: o.valueText};
    expect(byCode, {
      'NEUTROPHILS': '62',
      'LYMPHOCYTES': '30',
      'NEUTROPHILS_ABS': '4340',
      'LYMPHOCYTES_ABS': '2100',
      'RDW_CV': '13.1',
      'RDW_SD': '42.0',
      'MPV': '9.8',
    });
  });
}
