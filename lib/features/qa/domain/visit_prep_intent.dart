/// Whether a typed question is a request to prepare for a doctor visit
/// (opens the visit brief) rather than a question for Ask. A question that
/// only mentions a doctor ("Why do doctors ask for fasting?") stays in Ask.
class VisitPrepIntent {
  VisitPrepIntent._();

  static final RegExp _request = RegExp(
    r'\b(?:prepare|prep|get ready)\b.*\b(?:visit|appointment|doctor|consultation|checkup|check-up)\b'
    r'|\b(?:visit|doctor|appointment)\s+(?:brief|prep|preparation|summary)\b'
    r'|\bbrief\s+for\s+(?:my\s+|the\s+)?(?:doctor|visit|appointment)\b',
    caseSensitive: false,
  );

  static bool matches(String question) => _request.hasMatch(question);
}
