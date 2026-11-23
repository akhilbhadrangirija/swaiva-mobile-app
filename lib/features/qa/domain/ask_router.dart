import '../../../core/normalizer/biomarker_dictionary.dart';

/// Where a question is answered from (spec flow 2).
enum AskRoute {
  /// Value questions (last, trend, changed, compare, a known test name):
  /// SQL tools over results.
  sql,

  /// Open questions: full-text search over the profile's report text.
  fts,
}

/// Rule-based Dart router. No model decides the route.
class AskRouter {
  final BiomarkerDictionary dictionary;
  AskRouter(this.dictionary);

  static final RegExp _valueWords = RegExp(
    r'\b(last|latest|recent|previous|newest|trend|trending|change[ds]?|'
    r'changing|compare[ds]?|comparison|vs|versus|went up|went down|'
    r'increas\w*|decreas\w*|history|values?|readings?|results? for|'
    r'out of range|abnormal|flagged|how much|what (?:is|was) my)\b',
    caseSensitive: false,
  );

  AskRoute route(String question) {
    if (dictionary.matchCanonicalCode(question) != null) return AskRoute.sql;
    if (_valueWords.hasMatch(question)) return AskRoute.sql;
    return AskRoute.fts;
  }
}
