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
  final String description;

  BiomarkerDefinition({
    required this.code,
    required this.name,
    required this.category,
    required this.canonicalUnit,
    this.refLow,
    this.refHigh,
    required this.aliases,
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
      description: map['description'] as String? ?? '',
    );
  }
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
  late final List<MapEntry<String, BiomarkerDefinition>> _sortedAliases;

  BiomarkerDictionary(this._definitions) {
    for (final def in _definitions) {
      _codeMap[def.code] = def;
      for (final alias in def.aliases) {
        _aliasMap[_cleanString(alias)] = def;
      }
      _aliasMap[_cleanString(def.name)] = def;
      _aliasMap[_cleanString(def.code)] = def;
    }
    _sortedAliases = _aliasMap.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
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
      final pattern = RegExp('(^|\\s)${RegExp.escape(entry.key)}(\$|\\s)');
      if (pattern.hasMatch(cleaned)) {
        return entry.value.code;
      }
    }

    // Fallback: substring contains if key is at least 4 chars
    for (final entry in _sortedAliases) {
      if (entry.key.length >= 4 && cleaned.contains(entry.key)) {
        return entry.value.code;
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

  static String _cleanString(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
