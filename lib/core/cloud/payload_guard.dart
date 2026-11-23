import '../security/pii_scrubber.dart';

/// Why a payload was refused. Holds the rule name only, never the matched
/// text, so the reason itself cannot leak data into logs.
class PayloadRejected implements Exception {
  final String rule;
  PayloadRejected(this.rule);
  @override
  String toString() => 'PayloadRejected($rule)';
}

/// Last check before any text leaves the phone: no names, phone numbers,
/// IDs, emails or absolute dates (spec: "What the cloud receives").
///
/// Strict on purpose: a false positive only means the user sees the template
/// answer instead of an AI one.
class PayloadGuard {
  PayloadGuard._();

  static const _months =
      r'(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|'
      r'jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';

  /// Absolute date patterns. Numeric dates must use the same separator twice
  /// so value ranges like "3.5-10.5" are not mistaken for dates.
  static final List<RegExp> datePatterns = [
    RegExp(r'\b\d{1,2}([/\-.])\d{1,2}\1\d{2,4}\b'), // 12/08/2026, 12-8-26
    RegExp(r'\b\d{4}([/\-.])\d{1,2}\1\d{1,2}\b'), // 2026-08-12
    RegExp(
      '\\b\\d{1,2}(?:st|nd|rd|th)?\\s*(?:of\\s+)?$_months\\.?,?\\s*\\d{2,4}\\b',
      caseSensitive: false,
    ), // 12 Aug 2026, 12th August, 2026
    RegExp(
      '\\b$_months\\.?\\s+\\d{1,2}(?:st|nd|rd|th)?,?\\s+\\d{4}\\b',
      caseSensitive: false,
    ), // Aug 12, 2026
    RegExp('\\b$_months\\.?\\s*[\'’]?\\d{2,4}\\b', caseSensitive: false), // Aug 2026, Aug '26
    RegExp(
      r'\b(?:in|on|since|dated|year|from|till|until)\s+(?:19[5-9]\d|20\d{2})\b',
      caseSensitive: false,
    ), // "in 2024"
  ];

  static final RegExp _email =
      RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b');
  static final RegExp _indianMobile =
      RegExp(r'(?:\+?91[\s\-]?)?\b[6-9]\d{4}[\s\-]?\d{5}\b');
  static final RegExp _intlPhone = RegExp(r'\+\d{1,3}[\s\-]?\d[\d\s\-]{6,}\d');
  static final RegExp _aadhaar = RegExp(r'\b\d{4}[\s\-]?\d{4}[\s\-]?\d{4}\b');
  static final RegExp _longDigits = RegExp(r'\d{8,}');
  static final RegExp _uuid = RegExp(
    r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b',
    caseSensitive: false,
  );
  static final RegExp _idKeyword = RegExp(
    r'\b(?:UHID|MRN|IPD|OPD|PID|ABHA|patient\s*id|reg(?:istration)?\.?\s*(?:no|number)|'
    r'sample\s*(?:id|no)|lab\s*(?:id|no)|barcode|aadhaa?r|pan\s*(?:no|number))\b'
    r'[\s:#.\-]*[A-Za-z0-9\-/]{3,}',
    caseSensitive: false,
  );
  static final RegExp _honorificName = RegExp(
    r'\b(?:Dr|Mr|Mrs|Ms|Miss|Smt|Shri|Sri|Master|Baby)\.?\s+[A-Z][a-z]+',
  );
  /// A name field whose value was NOT redacted on the phone. The label with
  /// `[NAME_REDACTED]` after it (normal scrubbed OCR text) is fine.
  static final RegExp _nameMarker = RegExp(
    r'\b(?:patient|pt|client)\s*name\b(?![\s:.\-]*\[NAME_REDACTED\])',
    caseSensitive: false,
  );

  /// Throws [PayloadRejected] if [payload] contains anything identifying.
  /// [knownNames] are names held on the phone (profile display names) that
  /// must never be sent.
  static void verify(String payload, {Iterable<String> knownNames = const []}) {
    for (final p in datePatterns) {
      if (p.hasMatch(payload)) throw PayloadRejected('absolute_date');
    }
    if (_email.hasMatch(payload)) throw PayloadRejected('email');
    if (_indianMobile.hasMatch(payload) || _intlPhone.hasMatch(payload)) {
      throw PayloadRejected('phone');
    }
    if (_aadhaar.hasMatch(payload)) throw PayloadRejected('aadhaar');
    if (_uuid.hasMatch(payload)) throw PayloadRejected('record_id');
    if (_longDigits.hasMatch(payload)) throw PayloadRejected('long_number_id');
    if (_idKeyword.hasMatch(payload)) throw PayloadRejected('identifier');
    if (_nameMarker.hasMatch(payload)) throw PayloadRejected('name_field');
    if (_honorificName.hasMatch(payload)) throw PayloadRejected('name');
    final lower = payload.toLowerCase();
    for (final raw in knownNames) {
      final name = raw.trim().toLowerCase();
      if (name.length < 3 || _genericLabels.contains(name)) continue;
      if (RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(lower)) {
        throw PayloadRejected('known_name');
      }
    }
  }

  /// Display names that are generic labels, not identifiers.
  static const Set<String> _genericLabels = {
    'you', 'me', 'self', 'parent', 'mom', 'dad', 'mum', 'mother', 'father',
    'amma', 'appa', 'papa', 'mama', 'maa',
  };

  /// Replaces absolute dates with `[DATE]` (used on scrubbed OCR text before
  /// cloud extraction; the report date is detected locally instead).
  static String redactDates(String text) {
    var out = text;
    for (final p in datePatterns) {
      out = out.replaceAll(p, '[DATE]');
    }
    return out;
  }
}

/// Removes identifiers from a user's question before it can be sent.
class QuestionDeidentifier {
  QuestionDeidentifier._();

  static String deidentify(String question, {Iterable<String> knownNames = const []}) {
    var q = PiiScrubber.scrubRawText(question).trim();
    q = PayloadGuard.redactDates(q);
    for (final raw in knownNames) {
      final name = raw.trim();
      if (name.length < 3 || PayloadGuard._genericLabels.contains(name.toLowerCase())) {
        continue;
      }
      q = q.replaceAll(
        RegExp('\\b${RegExp.escape(name)}(?:\'s)?\\b', caseSensitive: false),
        'the person',
      );
    }
    // Honorific + capitalised word (e.g. "Dr Rao said ...").
    q = q.replaceAll(
      RegExp(r'\b(?:Dr|Mr|Mrs|Ms|Miss|Smt|Shri|Sri)\.?\s+[A-Z][a-z]+'),
      'a doctor',
    );
    return q;
  }
}
