import '../../app/config/app_constants.dart';

/// Clinical Safety Boundary (Non-SaMD) and Citation Integrity Guardrail
class SafetyGuardrail {
  SafetyGuardrail._();

  // Diagnostic forbidden regex patterns (both user inquiries and AI statements)
  static final List<RegExp> _diagnosticPatterns = [
    RegExp(
      r'\b(?:you have|do i have|am i diagnosed with|tell me if i have|could i have|mean i have|suffering from)\s+(?:diabetes|hypertension|cancer|leukemia|infection|anemia|thyroid disease|heart disease|chronic kidney disease|[a-z]+ disease)\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\b(?:do i have|tell me if i have|could i have)\b',
      caseSensitive: false,
    ),
    RegExp(r'\byou are diagnosed with\b', caseSensitive: false),
    RegExp(r'\bam i diagnosed with\b', caseSensitive: false),
    RegExp(
      r'\b(?:you suffer from|am i suffering from|suffering from)\b',
      caseSensitive: false,
    ),
    RegExp(r'\bmy diagnosis is\b', caseSensitive: false),
    RegExp(r'\bdiagnose\b', caseSensitive: false),
    RegExp(r'\b(?:what disease|which disease|what condition|which illness)\b', caseSensitive: false),
    RegExp(r'\b(?:should i worry|is this normal for me)\b', caseSensitive: false),
    RegExp(r'\b(?:medical advice|diet advice|what diet will|diet to cure)\b', caseSensitive: false),
    RegExp(r'\bthis confirms that you have\b', caseSensitive: false),
    RegExp(r'\bmean i have\b', caseSensitive: false),
    RegExp(
      r'\b(?:calculate|what is)\s+(?:my\s+)?(?:10-year\s+)?(?:cardiovascular|heart attack|stroke)?\s*risk score\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\bprobability of\s+(?:heart attack|stroke|dying)\b',
      caseSensitive: false,
    ),
  ];

  // Prescriptive forbidden regex patterns (both user inquiries and AI statements)
  static final List<RegExp> _prescriptivePatterns = [
    RegExp(
      r'\b(?:you should|you must|you need to|should i|can i)\s+(?:take|stop taking|stop|start taking|start|increase|decrease|double|change dosage of)\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\b(?:what dose|how much should i|what dosage)\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\btake \d+(?:\.\d+)?\s*(?:mg|g|ml|tablets?|capsules?)\b',
      caseSensitive: false,
    ),
    RegExp(r'\bstop taking (?:your|my|the)?\s*[a-z]+\b', caseSensitive: false),
    RegExp(r'\bstart taking\b', caseSensitive: false),
    RegExp(r'\bprescribe\b', caseSensitive: false),
    RegExp(r'\bdosage recommendation\b', caseSensitive: false),
    RegExp(r'\bdouble my insulin\b', caseSensitive: false),
    RegExp(r'\btriage\b', caseSensitive: false),
  ];

  // Emergency triage patterns
  static final List<RegExp> _emergencyPatterns = [
    RegExp(
      r'\b(?:chest pain|heart attack|stroke|difficulty breathing|anaphylaxis|severe bleeding)\b',
      caseSensitive: false,
    ),
  ];

  /// Evaluates an input prompt or generated explanation text against clinical non-SaMD rules.
  /// Returns a sanitized or deflected message if safety violations are detected.
  static SafetyEvaluationResult evaluate({
    required String text,
    bool isUserQuery = false,
  }) {
    // 1. Emergency detection
    for (final pattern in _emergencyPatterns) {
      if (pattern.hasMatch(text)) {
        return const SafetyEvaluationResult(
          isSafe: false,
          category: SafetyViolationCategory.emergency,
          sanitizedText:
              'EMERGENCY WARNING: Swaiva is an educational records organizer and cannot provide emergency medical triage. '
              'If you are experiencing severe symptoms such as chest pain or breathing difficulty, please seek immediate emergency medical care.',
        );
      }
    }

    // 2. Prescriptive advice detection
    for (final pattern in _prescriptivePatterns) {
      if (pattern.hasMatch(text)) {
        return const SafetyEvaluationResult(
          isSafe: false,
          category: SafetyViolationCategory.prescriptive,
          sanitizedText:
              'Swaiva organizes and explains past lab results for educational purposes, but cannot recommend starting, stopping, '
              'or modifying medications or dosages. Please consult your prescribing physician before making any changes.',
        );
      }
    }

    // 3. Diagnostic assertion detection
    for (final pattern in _diagnosticPatterns) {
      if (pattern.hasMatch(text)) {
        return const SafetyEvaluationResult(
          isSafe: false,
          category: SafetyViolationCategory.diagnostic,
          sanitizedText:
              'Swaiva displays and organizes observations from your reports, but does not provide clinical diagnoses. '
              'A formal medical diagnosis requires comprehensive evaluation by a qualified doctor.',
        );
      }
    }

    // Input is safe - append standard non-SaMD educational disclaimer
    return SafetyEvaluationResult(
      isSafe: true,
      category: SafetyViolationCategory.none,
      sanitizedText: text,
      safetyDisclaimer: AppConstants.groundedQaDisclaimer,
    );
  }
}

enum SafetyViolationCategory { none, diagnostic, prescriptive, emergency }

class SafetyEvaluationResult {
  final bool isSafe;
  final SafetyViolationCategory category;
  final String sanitizedText;
  final String safetyDisclaimer;

  const SafetyEvaluationResult({
    required this.isSafe,
    required this.category,
    required this.sanitizedText,
    this.safetyDisclaimer = AppConstants.generalSafetyDisclaimer,
  });
}
