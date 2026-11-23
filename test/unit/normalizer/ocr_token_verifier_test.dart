import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/normalizer/ocr_token_verifier.dart';

void main() {
  const sampleOcrText = '''
    DR. LAL PATHLABS NATIONAL REFERENCE LAB
    PATIENT NAME: ANIL KUMAR AGE: 45 Y / M
    INVESTIGATION                   RESULT    BIOLOGICAL REF INTERVAL
    Glycosylated Hemoglobin (HbA1c) 6.8       4.0 - 5.6 %
    Fasting Plasma Glucose          112       70 - 100 mg/dL
    Total Cholesterol               210       < 200 mg/dL
  ''';

  test('Valid numeric token maintains original confidence', () {
    final result = OcrTokenVerifier.verifyNumericToken(
      valueNumeric: 6.8,
      valueText: '6.8',
      rawOcrText: sampleOcrText,
      originalConfidence: 0.95,
    );

    expect(result.isVerified, isTrue);
    expect(result.adjustedConfidence, 0.95);
    expect(result.needsReview, isFalse);
  });

  test('Hallucinated numeric token not in OCR drops confidence to 0.40 and sets needsReview', () {
    // 9.4 is nowhere in sampleOcrText
    final result = OcrTokenVerifier.verifyNumericToken(
      valueNumeric: 9.4,
      valueText: '9.4',
      rawOcrText: sampleOcrText,
      originalConfidence: 0.95,
    );

    expect(result.isVerified, isFalse);
    expect(result.adjustedConfidence, 0.40);
    expect(result.needsReview, isTrue);
  });

  test('Integer numeric matching in OCR text', () {
    final result = OcrTokenVerifier.verifyNumericToken(
      valueNumeric: 112.0,
      valueText: '112',
      rawOcrText: sampleOcrText,
      originalConfidence: 0.90,
    );

    expect(result.isVerified, isTrue);
    expect(result.adjustedConfidence, 0.90);
    expect(result.needsReview, isFalse);
  });
}
