import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/features/qa/domain/ask_router.dart';

/// D-033: general health questions are answered as general information,
/// even when they name a test; questions about the records are not.
void main() {
  test('general questions', () {
    for (final q in [
      'Why do doctors ask for fasting before a sugar test?',
      'What is HbA1c?',
      'What are normal cholesterol levels?',
      'How does vitamin D affect bones?',
      'Is 110 fasting glucose high?',
      'Tell me about fasting glucose tests',
      'Can you explain what TSH means?',
      'What’s a lipid profile?',
      'define creatinine',
    ]) {
      expect(AskRouter.isGeneralQuestion(q), isTrue, reason: q);
    }
  });

  test('advice questions are general, even with "my"', () {
    for (final q in [
      'How can I reduce my cholesterol level',
      'What can I do to lower my sugar?',
      'how to improve vitamin D',
      'Ways to raise my haemoglobin',
      'Tips for maintaining a normal HbA1c',
    ]) {
      expect(AskRouter.isAdviceQuestion(q), isTrue, reason: q);
      expect(AskRouter.isGeneralQuestion(q), isTrue, reason: q);
    }
    expect(
      AskRouter.isGeneralQuestion('How can I reduce my last result?'),
      isFalse,
      reason: 'record words still win',
    );
    expect(AskRouter.isAdviceQuestion('How is my cholesterol?'), isFalse);
  });

  test('questions about the records', () {
    for (final q in [
      'What was my last fasting glucose?',
      'Show the trend of my HbA1c',
      'Has my total cholesterol changed?',
      'Did any report mention fatty liver?',
      'What did the ultrasound say?',
      "Is Amma's sugar OK?",
      "How is Alex Mathew's cholesterol?",
      'Which results are out of range?',
      'What is her latest TSH?',
      'Tell me about my vitamin D',
      'HbA1c',
      'thyroid antibodies',
    ]) {
      expect(AskRouter.isGeneralQuestion(q), isFalse, reason: q);
    }
  });
}
