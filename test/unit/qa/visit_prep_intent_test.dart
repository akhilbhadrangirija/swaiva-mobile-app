import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/features/qa/domain/visit_prep_intent.dart';

void main() {
  test('requests to prepare for a visit open the visit brief', () {
    for (final q in [
      'Prepare for doctor visit',
      'help me prepare for my appointment',
      'get ready for my checkup',
      'make a visit brief',
      'doctor summary please',
      'a brief for my doctor',
    ]) {
      expect(VisitPrepIntent.matches(q), isTrue, reason: q);
    }
  });

  test('questions that only mention a doctor or visit stay in Ask', () {
    for (final q in [
      'Why do doctors ask for fasting before a sugar test?',
      'What did the doctor note about my liver?',
      'When was my last visit to Riverside?',
      'Give me a brief answer about HbA1c',
    ]) {
      expect(VisitPrepIntent.matches(q), isFalse, reason: q);
    }
  });
}
