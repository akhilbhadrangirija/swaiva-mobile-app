/// Test codes that the prototype used in its demo data and keyword fallback
/// but that are not in `assets/data/biomarker_dictionary.json`. Real imports
/// get the dictionary code, so the same test ended up under two codes and
/// Ask found no results (D-032). Migration v6 renames stored rows; lookups
/// still accept either spelling.
class LegacyCodes {
  LegacyCodes._();

  /// Old code -> dictionary code.
  static const Map<String, String> toDictionary = {
    'GLUCOSE_FASTING': 'GLU_FASTING',
    'GLUCOSE_PP': 'GLU_PP',
    'CHOLESTEROL_TOTAL': 'CHOL_TOTAL',
    'LDL_CHOLESTEROL': 'CHOL_LDL',
    'VITAMIN_D': 'VIT_D_25OH',
    'VITAMIN_B12': 'VIT_B12',
  };

  /// The dictionary code for [code] ([code] itself if it is not old).
  static String normalise(String code) => toDictionary[code] ?? code;

  /// Every stored spelling of [code]: the dictionary code and its old name.
  static List<String> equivalents(String code) {
    final current = normalise(code);
    return [
      current,
      for (final e in toDictionary.entries)
        if (e.value == current) e.key,
    ];
  }
}
