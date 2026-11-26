import 'dart:convert';

import 'package:flutter/services.dart';

import '../../app/config/app_constants.dart';
import '../database/models/observation_entry.dart';

class BiomarkerDefinition {
  final String code;
  final String name;
  final String category;
  final String canonicalUnit;
  final double? refLow;
  final double? refHigh;
  final List<String> aliases;

  /// Names that match only a cell holding nothing else, never as a word in
  /// a longer line: `pct` is plateletcrit in a blood count but procalcitonin
  /// in biochemistry. When the code itself is listed, it is exact-only too.
  final List<String> exactAliases;
  final String description;

  BiomarkerDefinition({
    required this.code,
    required this.name,
    required this.category,
    required this.canonicalUnit,
    this.refLow,
    this.refHigh,
    required this.aliases,
    this.exactAliases = const [],
    required this.description,
  });

  factory BiomarkerDefinition.fromMap(Map<String, dynamic> map) {
    return BiomarkerDefinition(
      code: map['code'] as String,
      name: map['name'] as String,
      category: map['category'] as String,
      canonicalUnit: map['canonical_unit'] as String,
      refLow: (map['ref_low'] as num?)?.toDouble(),
      refHigh: (map['ref_high'] as num?)?.toDouble(),
      aliases: (map['aliases'] as List)
          .map((e) => (e as String).toLowerCase().trim())
          .toList(),
      exactAliases: [
        for (final e in map['exact_aliases'] as List? ?? const [])
          (e as String).toLowerCase().trim(),
      ],
      description: map['description'] as String? ?? '',
    );
  }
}

/// A cleaned alias with its matching patterns, compiled once.
class _AliasKey {
  final String key;
  final BiomarkerDefinition def;

  /// The key as whole words.
  final RegExp word;

  /// The key at the start of a word.
  final RegExp wordStart;

  _AliasKey(this.key, this.def)
    : word = RegExp('(^|\\s)${RegExp.escape(key)}(\$|\\s)'),
      wordStart = RegExp('(^|\\s)${RegExp.escape(key)}');
}

/// Parsed reference range bounds
class ParsedRefRange {
  final double? low;
  final double? high;
  final String rawText;

  const ParsedRefRange({this.low, this.high, required this.rawText});
}

/// Clinical biomarker dictionary and deterministic normalizer for Indian lab reports
class BiomarkerDictionary {
  final List<BiomarkerDefinition> _definitions;
  final Map<String, BiomarkerDefinition> _aliasMap = {};
  final Map<String, BiomarkerDefinition> _codeMap = {};

  /// Keys that may match inside a longer line, longest first. Keys that
  /// match only a whole cell are left out (see the constructor).
  late final List<_AliasKey> _sortedAliases;

  BiomarkerDictionary(this._definitions) {
    // An alias that loses a symbol when cleaned and ends up under four
    // characters ("sat %" -> "sat") matches only a cell that holds nothing
    // else: as a word it turned up in patient lines, and an age became
    // Transferrin Saturation 33 % (issue 007). So do a test's
    // `exact_aliases`. A key that some other alias, name or code spells
    // plainly still matches inside lines.
    final exactOnly = <String>{};
    final plain = <String>{};
    for (final def in _definitions) {
      _codeMap[def.code] = def;
      final exact = {for (final a in def.exactAliases) _cleanString(a)};
      for (final key in exact) {
        _aliasMap[key] = def;
        exactOnly.add(key);
      }
      for (final alias in def.aliases) {
        final key = _cleanString(alias);
        _aliasMap[key] = def;
        (key != alias.trim() && key.length < 4 ? exactOnly : plain).add(key);
      }
      for (final key in [_cleanString(def.name), _cleanString(def.code)]) {
        _aliasMap[key] = def;
        (exact.contains(key) ? exactOnly : plain).add(key);
      }
    }
    _sortedAliases = [
      for (final e in _aliasMap.entries)
        if (plain.contains(e.key) || !exactOnly.contains(e.key))
          _AliasKey(e.key, e.value),
    ]..sort((a, b) => b.key.length.compareTo(a.key.length));
  }

  /// Factory constructor loading bundled JSON asset
  static Future<BiomarkerDictionary> loadFromAsset([
    String path = AppConstants.biomarkerDictionaryPath,
  ]) async {
    final jsonString = await rootBundle.loadString(path);
    final map = jsonDecode(jsonString) as Map<String, dynamic>;
    final list = (map['biomarkers'] as List)
        .map((e) => BiomarkerDefinition.fromMap(e as Map<String, dynamic>))
        .toList();
    return BiomarkerDictionary(list);
  }

  /// Factory constructor from JSON string (convenient for testing)
  factory BiomarkerDictionary.fromJsonString(String jsonString) {
    final map = jsonDecode(jsonString) as Map<String, dynamic>;
    final list = (map['biomarkers'] as List)
        .map((e) => BiomarkerDefinition.fromMap(e as Map<String, dynamic>))
        .toList();
    return BiomarkerDictionary(list);
  }

  /// Maps a raw test name from a lab report to a canonical LOINC-like code.
  String? matchCanonicalCode(String rawTestName) {
    final cleaned = _cleanString(rawTestName);
    if (cleaned.isEmpty) return null;

    // Exact alias match
    if (_aliasMap.containsKey(cleaned)) {
      return _aliasMap[cleaned]!.code;
    }

    // Substring match for compound lab report headers & rows with boundary check
    for (final entry in _sortedAliases) {
      if (entry.key.length < 3) continue;
      if (entry.word.hasMatch(cleaned)) return entry.def.code;
    }

    // Fallback: a key of 4+ characters at the start of a word, for a value
    // glued to the name ("hemoglobin13 5"). Not inside a word, so
    // "immunoglobulin" is not read as "globulin" (issue 007).
    for (final entry in _sortedAliases) {
      if (entry.key.length >= 4 && entry.wordStart.hasMatch(cleaned)) {
        return entry.def.code;
      }
    }

    return null;
  }

  BiomarkerDefinition? getDefinition(String canonicalCode) {
    return _codeMap[canonicalCode];
  }

  /// Standardizes unit variations (e.g. "mg/dl", "MG/DL", "mg / dL" -> "mg/dL")
  String standardizeUnit(String? rawUnit) {
    if (rawUnit == null || rawUnit.trim().isEmpty) return '';
    final trimmed = rawUnit.trim().toLowerCase();

    // Counts and powers of ten, spaces ignored (issue 007). A cubic
    // millimetre is a microlitre. Same scale, same unit, so trends join:
    // 10^6/µL is million/μL, 10^5/µL lakh/μL; 10^3/µL and thou/µL stay
    // 10³/μL; 10^9/L stays 10⁹/L.
    final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
    const perUl = r'(?:[µμu]l|mcl|cumm|cmm|cu\.?mm)';
    // After a count word, OCR's "p" for µ is µL too ("thou/pL"); a bare
    // "/pL" is not (issue 008).
    const perUlCount = r'(?:[µμup]l|mcl|cumm|cmm|cu\.?mm)';
    final power = RegExp(
      '^(?:x)?10(?:[\\^°*]([3569])|([³⁵⁶⁹]))(?:cells?)?/($perUl|pl|l)\$',
    ).firstMatch(compact);
    if (power != null) {
      final e =
          power.group(1) ??
          const {'³': '3', '⁵': '5', '⁶': '6', '⁹': '9'}[power.group(2)]!;
      final unit = power.group(3) == 'l'
          ? const {'9': '10⁹/L'}[e]
          : const {'3': '10³/μL', '5': 'lakh/μL', '6': 'million/μL'}[e];
      return unit ?? rawUnit.trim();
    }
    if (RegExp('^(?:millions?|mill?)/$perUlCount\$').hasMatch(compact)) {
      return 'million/μL';
    }
    if (RegExp('^(?:lakhs?|lacs?)/$perUlCount\$').hasMatch(compact)) {
      return 'lakh/μL';
    }
    if (RegExp('^thou(?:sands?)?/$perUlCount\$').hasMatch(compact)) {
      return '10³/μL';
    }
    if (compact == 'cumm' ||
        RegExp('^/$perUl\$').hasMatch(compact) ||
        RegExp('^cells?/$perUlCount\$').hasMatch(compact)) {
      return '/μL';
    }
    if (compact == 'gms/dl' || compact == 'g%') return 'g/dL';
    // ESR per hour: "mm at 1 hr", "mm/1st hr", "mm in 1st hour", "mm/hour",
    // and OCR's "mm at 1 Ar" (issue 008).
    if (RegExp(r'^mm(?:/|at|in)?1(?:st)?[a-z]{1,4}$').hasMatch(compact) ||
        RegExp(r'^mm/(?:hours?|hrs?)$').hasMatch(compact)) {
      return 'mm/hr';
    }

    if (trimmed == 'mg/dl' || trimmed == 'mg / dl' || trimmed == 'mg/100ml') {
      return 'mg/dL';
    }
    if (trimmed == '%' || trimmed == 'percent' || trimmed == 'percentage') {
      return '%';
    }
    if (trimmed == 'g/dl' || trimmed == 'gm/dl' || trimmed == 'gm%') {
      return 'g/dL';
    }
    if (trimmed == 'ng/ml' || trimmed == 'ng / ml') {
      return 'ng/mL';
    }
    // Micro spellings: micro sign (U+00B5), Greek mu, "u" or "mcg" all
    // become Greek mu (issue 006).
    if (trimmed == 'µg/dl' ||
        trimmed == 'μg/dl' ||
        trimmed == 'ug/dl' ||
        trimmed == 'mcg/dl') {
      return 'μg/dL';
    }
    if (trimmed == 'µg/l' || trimmed == 'μg/l' || trimmed == 'ug/l') {
      return 'μg/L';
    }
    if (trimmed == 'µmol/l' || trimmed == 'μmol/l' || trimmed == 'umol/l') {
      return 'μmol/L';
    }
    if (trimmed == 'ng/dl' || trimmed == 'ng / dl') {
      return 'ng/dL';
    }
    if (trimmed == 'nmol/l') {
      return 'nmol/L';
    }
    if (trimmed == 'miu/ml') {
      return 'mIU/mL';
    }
    if (trimmed == 'mg/l') {
      return 'mg/L';
    }
    if (trimmed == 'fl') {
      return 'fL';
    }
    if (trimmed == 'million/µl' ||
        trimmed == 'million/μl' ||
        trimmed == 'million/ul' ||
        trimmed == 'millions/µl' ||
        trimmed == 'millions/μl' ||
        trimmed == 'millions/ul' ||
        trimmed == 'million/cumm' ||
        trimmed == 'millions/cumm') {
      return 'million/μL';
    }
    if (trimmed == 'pg/ml' || trimmed == 'pg / ml') {
      return 'pg/mL';
    }
    if (trimmed == 'u/l' || trimmed == 'iu/l' || trimmed == 'u / l') {
      return 'U/L';
    }
    if (trimmed == 'μiu/ml' ||
        trimmed == 'µiu/ml' ||
        trimmed == 'uiu/ml' ||
        trimmed == 'microu/ml') {
      return 'μIU/mL';
    }
    if (trimmed == '/μl' ||
        trimmed == '/µl' ||
        trimmed == 'cells/µl' ||
        trimmed == 'cells/μl' ||
        trimmed == 'cells/ul' ||
        trimmed == '/cumm' ||
        trimmed == 'cells/cumm' ||
        trimmed == '/ul') {
      return '/μL';
    }
    if (trimmed == 'mm/hr' || trimmed == 'mm / hr' || trimmed == 'mm 1st hr') {
      return 'mm/hr';
    }
    // mmol/L and mEq/L are equal only for monovalent ions, so they stay
    // separate units.
    if (trimmed == 'meq/l' || trimmed == 'meq / l') {
      return 'mEq/L';
    }
    if (trimmed == 'mmol/l' || trimmed == 'mmol / l') {
      return 'mmol/L';
    }
    if (trimmed == 'lakh/μl' ||
        trimmed == 'lakh/µl' ||
        trimmed == 'lakh/ul' ||
        trimmed == 'lakhs/µl' ||
        trimmed == 'lakhs/μl' ||
        trimmed == 'lakhs/ul' ||
        trimmed == 'lakh/cumm' ||
        trimmed == 'lakhs/cumm') {
      return 'lakh/μL';
    }
    return rawUnit.trim();
  }

  /// Deterministically parses reference ranges (e.g., "4.0 - 5.6", "< 200", "70 - 100")
  ParsedRefRange parseReferenceRange(String? rawRange) {
    if (rawRange == null || rawRange.trim().isEmpty) {
      return const ParsedRefRange(rawText: '');
    }

    final trimmed = rawRange.trim();
    // Pattern: 4.0 - 5.6 or 70.0 - 99.0 or 10 to 20
    final rangeRegex = RegExp(
      r'([0-9]+(?:\.[0-9]+)?)\s*(?:-|to)\s*([0-9]+(?:\.[0-9]+)?)',
    );
    final match = rangeRegex.firstMatch(trimmed);
    if (match != null) {
      final low = double.tryParse(match.group(1)!);
      final high = double.tryParse(match.group(2)!);
      return ParsedRefRange(low: low, high: high, rawText: trimmed);
    }

    // Pattern: < 200 or <= 100
    final lessThanRegex = RegExp(r'(?:<|<=)\s*([0-9]+(?:\.[0-9]+)?)');
    final ltMatch = lessThanRegex.firstMatch(trimmed);
    if (ltMatch != null) {
      final high = double.tryParse(ltMatch.group(1)!);
      return ParsedRefRange(low: 0.0, high: high, rawText: trimmed);
    }

    // Pattern: > 50 or >= 60
    final greaterThanRegex = RegExp(r'(?:>|>=)\s*([0-9]+(?:\.[0-9]+)?)');
    final gtMatch = greaterThanRegex.firstMatch(trimmed);
    if (gtMatch != null) {
      final low = double.tryParse(gtMatch.group(1)!);
      return ParsedRefRange(low: low, high: null, rawText: trimmed);
    }

    return ParsedRefRange(rawText: trimmed);
  }

  /// Computes AbnormalFlag deterministically by comparing numeric value to reference bounds
  AbnormalFlag computeAbnormalFlag({
    required double? value,
    required double? refLow,
    required double? refHigh,
  }) {
    if (value == null || (refLow == null && refHigh == null)) {
      return AbnormalFlag.unknown;
    }

    if (refLow != null && value < refLow) {
      return AbnormalFlag.low;
    }
    if (refHigh != null && value > refHigh) {
      return AbnormalFlag.high;
    }
    return AbnormalFlag.normal;
  }

  /// [s] as the dictionary compares names: lower case, every mark a space,
  /// spaces collapsed ("CONCENTRATION (MCHC)" → "concentration mchc").
  static String cleanKey(String s) => _cleanString(s);

  static String _cleanString(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
