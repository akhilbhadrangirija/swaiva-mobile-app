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

  static final RegExp _questionForm = RegExp(
    r'^\s*(?:why|what|how|when|which|who|is|are|does|do|can|could|should|'
    r'would|will|define|meaning of)\b',
    caseSensitive: false,
  );

  /// First person or another person: the question is about someone's own
  /// health, not general knowledge.
  static final RegExp _personal = RegExp(
    r"\b(?:my|me|mine|i|i'm|i've|i'd|our|us|we|he|she|his|her|him)\b",
    caseSensitive: false,
  );

  /// Signs that a question is about the stored records: a past event or
  /// record words.
  static final RegExp _aboutRecords = RegExp(
    r'\b(?:last|latest|recent|previous|newest|earlier|trend\w*|reports?|'
    r'results?|readings?|history|compare\w*|chang\w*|out of range|'
    r'abnormal|flagged|'
    r'did|was|were|had|ultrasound|scan|x-?ray|mri|prescription\w*|'
    r'medicines?|medications?|tablets?|vault|records?|uploaded)\b',
    caseSensitive: false,
  );

  static final RegExp _possessive = RegExp(
    r"\b(?!(?:what|it|that|there|who|how|where|let|he|she|here|when)'s\b)"
    r"[A-Za-z]+'s\b",
    caseSensitive: false,
  );

  /// A general health question ("Why do doctors ask for fasting before a
  /// sugar test?", "What is HbA1c?"): phrased as a question, with nothing
  /// pointing at the person's records. Answered as general information
  /// without looking at the records, even if it names a test (D-033).
  static bool isGeneralQuestion(String question) {
    final text = question.replaceAll('’', "'");
    final q = text.replaceFirst(_opener, '');
    if (_aboutRecords.hasMatch(q) || _possessive.hasMatch(q)) return false;
    if (isAdviceQuestion(text)) return true;
    final asked = q != text || _questionForm.hasMatch(q);
    return asked && !_personal.hasMatch(q);
  }

  static final RegExp _advice = RegExp(
    r'^\s*(?:(?:how|what)\s+(?:can|could|do|should|would|might)\s+(?:i|we)\s+'
    r'(?:do\s+to\s+)?|(?:are there\s+)?(?:ways?|tips|things)\s+(?:to|for)\s+|'
    r'how\s+to\s+)'
    r'(?:reduc|lower|decreas|increas|rais|improv|control|manag|'
    r'bring(?:ing)?\s+down|maintain|prevent|avoid|keep|boost|fix|'
    r'normali[sz])\w*\b',
    caseSensitive: false,
  );

  /// "How can I reduce my cholesterol?", "Ways to raise vitamin D": asks
  /// what helps in general, even when it says "my". Answered as general
  /// information (never a medicine change: the general sentence checks
  /// still apply), opened by the latest stored value of the test, if any.
  static bool isAdviceQuestion(String question) =>
      _advice.hasMatch(question.replaceAll('’', "'"));

  /// "Tell me about…", "Can you explain to me why…": the "me" here is not
  /// about the person's records.
  static final RegExp _opener = RegExp(
    r'^\s*(?:(?:can|could|would) you\s+|please\s+)?'
    r'(?:tell me(?: about)?|explain(?: to me)?|help me understand)\s+',
    caseSensitive: false,
  );

  AskRoute route(String question) {
    if (dictionary.matchCanonicalCode(question) != null) return AskRoute.sql;
    if (_valueWords.hasMatch(question)) return AskRoute.sql;
    return AskRoute.fts;
  }
}
