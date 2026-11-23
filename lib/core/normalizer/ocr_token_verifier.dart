/// Deterministic OCR cross-verifier ensuring numbers extracted by LLMs
/// actually exist as literal substrings or tokens in the raw ML Kit OCR text.
class OcrTokenVerifier {
  OcrTokenVerifier._();

  /// Verifies if [valueNumeric] or [valueText] is found within [rawOcrTokens].
  /// If mismatched, returns confidence degraded to 0.40 and needsReview = true.
  static VerificationResult verifyNumericToken({
    required double? valueNumeric,
    required String valueText,
    required String rawOcrText,
    required double originalConfidence,
  }) {
    if (valueNumeric == null && valueText.trim().isEmpty) {
      return const VerificationResult(
        isVerified: false,
        adjustedConfidence: 0.40,
        needsReview: true,
      );
    }

    final normalizedOcr = _normalizeText(rawOcrText);
    final textQuery = _normalizeText(valueText);

    // 1. Literal string match
    if (normalizedOcr.contains(textQuery)) {
      return VerificationResult(
        isVerified: true,
        adjustedConfidence: originalConfidence,
        needsReview: originalConfidence < 0.80,
      );
    }

    // 2. Numeric variation match (e.g. 6.80 vs 6.8)
    if (valueNumeric != null) {
      final numStr1 = valueNumeric.toString();
      final numStr2 = valueNumeric.toStringAsFixed(1);
      final numStr3 = valueNumeric.toStringAsFixed(2);
      final intStr = valueNumeric.toInt().toString();

      if (normalizedOcr.contains(numStr1) ||
          normalizedOcr.contains(numStr2) ||
          normalizedOcr.contains(numStr3) ||
          (valueNumeric == valueNumeric.toInt() &&
              normalizedOcr.contains(intStr))) {
        return VerificationResult(
          isVerified: true,
          adjustedConfidence: originalConfidence,
          needsReview: originalConfidence < 0.80,
        );
      }
    }

    // Mismatched: Number not present in OCR text (potential hallucination)
    // Per PRD Section 2.2 / Feature 2: drop confidence to 0.40 and flag NEEDS_REVIEW
    return const VerificationResult(
      isVerified: false,
      adjustedConfidence: 0.40,
      needsReview: true,
    );
  }

  static String _normalizeText(String input) {
    return input.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

class VerificationResult {
  final bool isVerified;
  final double adjustedConfidence;
  final bool needsReview;

  const VerificationResult({
    required this.isVerified,
    required this.adjustedConfidence,
    required this.needsReview,
  });
}
