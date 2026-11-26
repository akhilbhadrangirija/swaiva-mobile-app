// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/normalizer/printed_number.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';
import 'package:swaiva_app/features/extraction/domain/on_device_drafts.dart';

/// Draft-quality benchmark (issue 001, plan step 7).
///
/// Measures the rows an everyday phone pre-fills in the review screen when
/// nothing is sent (`OnDeviceDrafts.fromText`, the OCR-text path), against
/// hand-checked expected rows. Fixtures live in
/// `test/benchmark/fixtures/draft_reports/{synthetic,real}/` as
/// `NAME.txt` (OCR text) + `NAME.expected.json`; see the README there.
///
/// - Synthetic fixtures are committed and have regression floors below.
/// - Real fixtures (de-identified OCR text of real reports) are git-ignored
///   and only reported, never gated.
/// - A pre-filled value that is not printed in the text fails every fixture.
///
/// Set `SWAIVA_DRAFT_BENCH_JSON=<path>` to also write the results as JSON.
/// Not measured here: ML Kit's layout pass (`extractFromRecognizedText`),
/// which needs page images and runs only on a phone.
const _fixtureRoot = 'test/benchmark/fixtures/draft_reports';

/// Floors for the committed synthetic set. Raise them when extraction gets
/// better; never lower them to make a change pass.
/// Baseline 25 Nov 2026 (2daaf4d): recall 34/42, values 33/42, units
/// 31/33, ranges 33/33, 2 extra rows. After D-044: 37/42, 36/42, 34/36,
/// 36/36, none. After issue 006 (D-045), with fixture 07 added: recall
/// 52/52, values 52/52, units 50/51, ranges 51/51, no extra rows.
/// Issue 007 (plan 002) adds fixtures 08-11. Fixture 09 has one row that
/// cannot be read right by design ("Lymphocytes 2 31 %": a stray digit
/// before the value; the first number is kept and the row is marked for a
/// check, D-046), so values are 71/72 with it, not a regression: the value
/// floor is 0.98 from step 3 on. After plan 002 (D-046, D-047): recall
/// 94/94, values 93/94 (that row, flagged), units 93/93, ranges 93/93,
/// names 10/10, no extra rows. Issue 008 (plan 003, D-048) adds fixtures
/// 12-16: recall 126/126, values 125/126 (fixture 09's row), units, ranges
/// and names (26/26) all right, no extra rows; the value floor is 0.99.
const _syntheticFloors = (
  recall: 1.0,
  valueAccuracy: 0.99,
  unitAccuracy: 1.0,
  rangeAccuracy: 1.0,
  nameAccuracy: 1.0,
  maxExtraRows: 0,
  // Every wrong pre-filled value asks for a check (D-047).
  maxWrongUnflagged: 0,
);

void main() {
  final dict = BiomarkerDictionary.fromJsonString(
    File('assets/data/biomarker_dictionary.json').readAsStringSync(),
  );
  final extractor = LocalDocumentExtractor(dictionary: dict);

  final synthetic = _loadFixtures('$_fixtureRoot/synthetic', dict);
  final real = _loadFixtures('$_fixtureRoot/real', dict);

  final results = <String, List<FixtureScore>>{
    'synthetic': [for (final f in synthetic) _score(f, extractor, dict)],
    'real': [for (final f in real) _score(f, extractor, dict)],
  };

  setUpAll(() {
    for (final entry in results.entries) {
      if (entry.value.isEmpty) continue;
      print('\nDraft quality — ${entry.key} fixtures');
      print(_table(entry.value));
      for (final s in entry.value) {
        for (final m in s.misses) {
          print('  ${s.name}: $m');
        }
      }
    }
    if (real.isEmpty) {
      print('\nNo real fixtures in $_fixtureRoot/real (see its README).');
    }
    final out = Platform.environment['SWAIVA_DRAFT_BENCH_JSON'];
    if (out != null && out.isNotEmpty) {
      File(out).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          for (final e in results.entries)
            e.key: {
              'total': Totals.of(e.value).toJson(),
              'fixtures': [for (final s in e.value) s.toJson()],
            },
        }),
      );
      print('Wrote $out');
    }
  });

  test('the synthetic fixture set is present', () {
    expect(synthetic.length, greaterThanOrEqualTo(16));
  });

  test('no pre-filled value is missing from the report text', () {
    for (final s in [...results['synthetic']!, ...results['real']!]) {
      expect(s.invented, isEmpty, reason: s.name);
    }
  });

  test('synthetic set stays at or above its floors', () {
    final t = Totals.of(results['synthetic']!);
    expect(t.recall, greaterThanOrEqualTo(_syntheticFloors.recall));
    expect(
      t.valueAccuracy,
      greaterThanOrEqualTo(_syntheticFloors.valueAccuracy),
    );
    expect(t.unitAccuracy, greaterThanOrEqualTo(_syntheticFloors.unitAccuracy));
    expect(
      t.rangeAccuracy,
      greaterThanOrEqualTo(_syntheticFloors.rangeAccuracy),
    );
    expect(t.nameAccuracy, greaterThanOrEqualTo(_syntheticFloors.nameAccuracy));
    expect(t.extraRows, lessThanOrEqualTo(_syntheticFloors.maxExtraRows));
    expect(
      t.wrongUnflagged,
      lessThanOrEqualTo(_syntheticFloors.maxWrongUnflagged),
    );
  });

  test('scoring: values compare as numbers, units and ranges loosely', () {
    expect(_sameValue('7,800', '7800'), isTrue);
    expect(_sameValue('138.0', '138'), isTrue);
    expect(_sameValue('Negative', 'negative'), isTrue);
    expect(_sameValue('7', '7800'), isFalse);
    expect(_sameValue('0,17', '0.17'), isTrue);
    expect(_sameValue('0,17', '17'), isFalse);
    expect(_sameUnit('µIU/mL', 'μIU/mL', dict), isTrue);
    expect(_sameUnit('/cumm', '/μL', dict), isTrue);
    expect(_sameUnit('mg / dl', 'mg/dL', dict), isTrue);
    expect(_sameUnit('', 'mg/dL', dict), isFalse);
    expect(_sameRange('70 - 100', '70-100'), isTrue);
    expect(_sameRange('0.27 – 4.20', '0.27-4.20'), isTrue);
    expect(_sameRange('<200', '< 200'), isTrue);
    expect(_sameRange('', '20-30'), isFalse);
    expect(
      _sameName('Hemoglobin  (Hb)', 'hemoglobin (hb)', 'HEMOGLOBIN', dict),
      isTrue,
    );
    expect(
      _sameName('Hemoglobin', 'Hemoglobin (Hb)', 'HEMOGLOBIN', dict),
      isTrue,
    );
    expect(
      _sameName('© Hemoglobin (Hb)', 'Hemoglobin (Hb)', 'HEMOGLOBIN', dict),
      isFalse,
    );
  });
}

// ---------------------------------------------------------------------------
// Fixtures

class ExpectedRow {
  final String code;
  final String value;
  final String? unit; // null: not scored
  final String? range; // null: not scored; '' = no range printed
  final String? name; // null: not scored
  const ExpectedRow(this.code, this.value, this.unit, this.range, this.name);
}

class Fixture {
  final String name;
  final String source;
  final String layout;
  final String text;
  final DateTime? reportDate;
  final List<ExpectedRow> rows;
  const Fixture(
    this.name,
    this.source,
    this.layout,
    this.text,
    this.reportDate,
    this.rows,
  );
}

List<Fixture> _loadFixtures(String dir, BiomarkerDictionary dict) {
  final d = Directory(dir);
  if (!d.existsSync()) return const [];
  final texts =
      d
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.txt'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [for (final t in texts) _loadFixture(t, dict)];
}

Fixture _loadFixture(File txt, BiomarkerDictionary dict) {
  final base = txt.path.substring(0, txt.path.length - '.txt'.length);
  final name = base.split(Platform.pathSeparator).last;
  final exp = File('$base.expected.json');
  if (!exp.existsSync()) {
    throw StateError('$name: missing ${exp.path}');
  }
  final json = jsonDecode(exp.readAsStringSync()) as Map<String, dynamic>;
  final rows = <ExpectedRow>[];
  for (final r in (json['rows'] as List).cast<Map<String, dynamic>>()) {
    final code = r['code'] as String;
    // A typo in a code would quietly count as a miss: require dictionary
    // codes unless the fixture says the test is not in the dictionary.
    if (dict.getDefinition(code) == null && r['not_in_dictionary'] != true) {
      throw StateError(
        '$name: "$code" is not a dictionary code '
        '(add "not_in_dictionary": true if that is intended)',
      );
    }
    rows.add(
      ExpectedRow(
        code,
        r['value'].toString(),
        r['unit'] as String?,
        r['range'] as String?,
        r['name'] as String?,
      ),
    );
  }
  final date = json['report_date'] as String?;
  return Fixture(
    name,
    json['source'] as String? ?? 'unknown',
    json['layout'] as String? ?? '',
    txt.readAsStringSync(),
    date == null ? null : DateTime.parse(date),
    rows,
  );
}

// ---------------------------------------------------------------------------
// Scoring

class FixtureScore {
  final String name;
  final int expected;
  final int found;
  final int valueOk;
  final int unitScored;
  final int unitOk;
  final int rangeScored;
  final int rangeOk;
  final int nameScored;
  final int nameOk;

  /// Found rows with a wrong value that carry a check hint, and that don't.
  final int wrongFlagged;
  final int wrongUnflagged;

  /// Found rows with a right value that carry a check hint.
  final int rightFlagged;
  final int extraRows;
  final bool? dateOk; // null: no date in the fixture
  final List<String> invented;
  final List<String> misses;

  const FixtureScore({
    required this.name,
    required this.expected,
    required this.found,
    required this.valueOk,
    required this.unitScored,
    required this.unitOk,
    required this.rangeScored,
    required this.rangeOk,
    required this.nameScored,
    required this.nameOk,
    required this.wrongFlagged,
    required this.wrongUnflagged,
    required this.rightFlagged,
    required this.extraRows,
    required this.dateOk,
    required this.invented,
    required this.misses,
  });

  Map<String, Object?> toJson() => {
    'name': name,
    'expected': expected,
    'found': found,
    'value_ok': valueOk,
    'unit_scored': unitScored,
    'unit_ok': unitOk,
    'range_scored': rangeScored,
    'range_ok': rangeOk,
    'name_scored': nameScored,
    'name_ok': nameOk,
    'wrong_flagged': wrongFlagged,
    'wrong_unflagged': wrongUnflagged,
    'right_flagged': rightFlagged,
    'extra_rows': extraRows,
    'date_ok': dateOk,
    'invented': invented,
    'misses': misses,
  };
}

FixtureScore _score(
  Fixture f,
  LocalDocumentExtractor extractor,
  BiomarkerDictionary dict,
) {
  final drafts = OnDeviceDrafts.fromText(f.text, extractor);
  final byCode = <String, DraftResult>{};
  for (final d in drafts) {
    byCode.putIfAbsent(DraftSaver.codeFor(dict, d.testName), () => d);
  }
  final expectedCodes = {for (final r in f.rows) r.code};
  final misses = <String>[];
  var found = 0, valueOk = 0, unitScored = 0, unitOk = 0;
  var rangeScored = 0, rangeOk = 0, nameScored = 0, nameOk = 0;
  var wrongFlagged = 0, wrongUnflagged = 0, rightFlagged = 0;

  for (final r in f.rows) {
    final d = byCode[r.code];
    if (d == null) {
      misses.add('${r.code}: not found');
      continue;
    }
    found++;
    final flag = d.check == null ? '' : ' (flagged: ${d.check})';
    if (_sameValue(d.valueText, r.value)) {
      valueOk++;
      if (d.check != null) {
        rightFlagged++;
        misses.add('${r.code}: right value "${d.valueText}"$flag');
      }
    } else {
      d.check == null ? wrongUnflagged++ : wrongFlagged++;
      misses.add(
        '${r.code}: value "${d.valueText}", expected "${r.value}"$flag',
      );
    }
    if (r.unit != null) {
      unitScored++;
      if (_sameUnit(d.unit, r.unit!, dict)) {
        unitOk++;
      } else {
        misses.add('${r.code}: unit "${d.unit}", expected "${r.unit}"');
      }
    }
    if (r.range != null) {
      rangeScored++;
      if (_sameRange(d.refText, r.range!)) {
        rangeOk++;
      } else {
        misses.add('${r.code}: range "${d.refText}", expected "${r.range}"');
      }
    }
    if (r.name != null) {
      nameScored++;
      if (_sameName(d.testName, r.name!, r.code, dict)) {
        nameOk++;
      } else {
        misses.add('${r.code}: name "${d.testName}", expected "${r.name}"');
      }
    }
  }

  final extras = byCode.keys.where((c) => !expectedCodes.contains(c)).toList();
  for (final c in extras) {
    misses.add(
      '$c: extra row "${byCode[c]!.testName} ${byCode[c]!.valueText}"',
    );
  }

  bool? dateOk;
  if (f.reportDate != null) {
    final detected = extractor
        .extractFromText(docId: 'bench', rawText: f.text, fallbackDate: 0)
        .detectedReportDate;
    final dt = detected == null || detected == 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(detected);
    dateOk =
        dt != null &&
        dt.year == f.reportDate!.year &&
        dt.month == f.reportDate!.month &&
        dt.day == f.reportDate!.day;
    if (!dateOk) {
      misses.add(
        'report date ${dt?.toIso8601String().split('T').first ?? 'not found'}, '
        'expected ${f.reportDate!.toIso8601String().split('T').first}',
      );
    }
  }

  return FixtureScore(
    name: f.name,
    expected: f.rows.length,
    found: found,
    valueOk: valueOk,
    unitScored: unitScored,
    unitOk: unitOk,
    rangeScored: rangeScored,
    rangeOk: rangeOk,
    nameScored: nameScored,
    nameOk: nameOk,
    wrongFlagged: wrongFlagged,
    wrongUnflagged: wrongUnflagged,
    rightFlagged: rightFlagged,
    extraRows: extras.length,
    dateOk: dateOk,
    invented: [
      for (final d in drafts)
        if (!DraftResult.isPrintedIn(d.valueText, f.text))
          '${d.testName} ${d.valueText}',
    ],
    misses: misses,
  );
}

/// Numbers compare as the app reads them ([PrintedNumber]: `7,800` is
/// 7800, `0,17` is 0.17), words ignoring case.
bool _sameValue(String got, String expected) {
  final a = PrintedNumber.parse(got), b = PrintedNumber.parse(expected);
  if (a != null && b != null) return a == b;
  return got.trim().toLowerCase() == expected.trim().toLowerCase();
}

bool _sameUnit(String got, String expected, BiomarkerDictionary dict) {
  String n(String s) => dict
      .standardizeUnit(s.replaceAll(RegExp(r'\s+'), ''))
      .replaceAll('µ', 'μ')
      .toLowerCase();
  if (got.trim().isEmpty || expected.trim().isEmpty) {
    return got.trim().isEmpty && expected.trim().isEmpty;
  }
  return n(got) == n(expected);
}

bool _sameRange(String got, String expected) {
  String n(String s) =>
      s.replaceAll(RegExp(r'[–—]'), '-').replaceAll(RegExp(r'\s+'), '');
  return n(got) == n(expected);
}

/// The printed name (case and spacing ignored), or the dictionary's name for
/// the test, which a draft shows when the printed one leads elsewhere (D-044).
bool _sameName(
  String got,
  String expected,
  String code,
  BiomarkerDictionary dict,
) {
  String n(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  return n(got) == n(expected) ||
      n(got) == n(dict.getDefinition(code)?.name ?? '');
}

// ---------------------------------------------------------------------------
// Totals and report

class Totals {
  final int expected, found, valueOk, unitScored, unitOk, rangeScored, rangeOk;
  final int nameScored, nameOk, wrongFlagged, wrongUnflagged, rightFlagged;
  final int extraRows, datesScored, datesOk;
  const Totals(
    this.expected,
    this.found,
    this.valueOk,
    this.unitScored,
    this.unitOk,
    this.rangeScored,
    this.rangeOk,
    this.nameScored,
    this.nameOk,
    this.wrongFlagged,
    this.wrongUnflagged,
    this.rightFlagged,
    this.extraRows,
    this.datesScored,
    this.datesOk,
  );

  factory Totals.of(List<FixtureScore> s) {
    int sum(int Function(FixtureScore) f) => s.fold(0, (a, x) => a + f(x));
    return Totals(
      sum((x) => x.expected),
      sum((x) => x.found),
      sum((x) => x.valueOk),
      sum((x) => x.unitScored),
      sum((x) => x.unitOk),
      sum((x) => x.rangeScored),
      sum((x) => x.rangeOk),
      sum((x) => x.nameScored),
      sum((x) => x.nameOk),
      sum((x) => x.wrongFlagged),
      sum((x) => x.wrongUnflagged),
      sum((x) => x.rightFlagged),
      sum((x) => x.extraRows),
      s.where((x) => x.dateOk != null).length,
      s.where((x) => x.dateOk == true).length,
    );
  }

  static double _r(int a, int b) => b == 0 ? 1.0 : a / b;
  double get recall => _r(found, expected);
  double get valueAccuracy => _r(valueOk, expected);
  double get unitAccuracy => _r(unitOk, unitScored);
  double get rangeAccuracy => _r(rangeOk, rangeScored);
  double get nameAccuracy => _r(nameOk, nameScored);

  Map<String, Object?> toJson() => {
    'expected': expected,
    'recall': recall,
    'value_accuracy': valueAccuracy,
    'unit_accuracy': unitAccuracy,
    'range_accuracy': rangeAccuracy,
    'name_accuracy': nameAccuracy,
    'wrong_flagged': wrongFlagged,
    'wrong_unflagged': wrongUnflagged,
    'right_flagged': rightFlagged,
    'extra_rows': extraRows,
    'dates': '$datesOk/$datesScored',
  };
}

String _pct(int a, int b) =>
    b == 0 ? '–' : '${(100 * a / b).toStringAsFixed(0)}% ($a/$b)';

String _table(List<FixtureScore> scores) {
  final t = Totals.of(scores);
  final b = StringBuffer()
    ..writeln(
      '| Fixture | Rows | Found | Value right | Unit right | '
      'Range right | Name right | Wrong, flagged | Right, flagged | '
      'Extra | Date |',
    )
    ..writeln('|---|---|---|---|---|---|---|---|---|---|---|');
  for (final s in scores) {
    b.writeln(
      '| ${s.name} | ${s.expected} | ${_pct(s.found, s.expected)} | '
      '${_pct(s.valueOk, s.expected)} | ${_pct(s.unitOk, s.unitScored)} | '
      '${_pct(s.rangeOk, s.rangeScored)} | '
      '${_pct(s.nameOk, s.nameScored)} | '
      '${_pct(s.wrongFlagged, s.wrongFlagged + s.wrongUnflagged)} | '
      '${s.rightFlagged} | ${s.extraRows} | '
      '${s.dateOk == null ? '–' : (s.dateOk! ? 'yes' : 'no')} |',
    );
  }
  b.write(
    '| **All** | ${t.expected} | ${_pct(t.found, t.expected)} | '
    '${_pct(t.valueOk, t.expected)} | ${_pct(t.unitOk, t.unitScored)} | '
    '${_pct(t.rangeOk, t.rangeScored)} | '
    '${_pct(t.nameOk, t.nameScored)} | '
    '${_pct(t.wrongFlagged, t.wrongFlagged + t.wrongUnflagged)} | '
    '${t.rightFlagged} | ${t.extraRows} | '
    '${t.datesOk}/${t.datesScored} |',
  );
  return b.toString();
}
