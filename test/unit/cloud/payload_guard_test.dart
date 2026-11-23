import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/grounding/fact_prompt_builder.dart';
import 'package:swaiva_app/core/ai/grounding/relative_date.dart';
import 'package:swaiva_app/core/cloud/payload_guard.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';

import '../../helpers/cloud_fakes.dart';

void main() {
  group('PayloadGuard rejects identifying content', () {
    final cases = <String, String>{
      'numeric date dd/mm/yyyy': 'glucose on 12/08/2026',
      'numeric date dd-mm-yy': 'glucose 12-8-26',
      'iso date': 'tested 2026-08-12',
      'dotted date': 'on 1.5.2024',
      'day month year': 'report of 12 Aug 2026',
      'ordinal day month': 'on 3rd of March, 2025',
      'month day year': 'August 12, 2026',
      'month year': 'since Aug 2026',
      'month apostrophe year': "in Mar '25",
      'bare year with preposition': 'diagnosed in 2024',
      'indian mobile': 'call 98765 43210',
      'indian mobile +91': '+91-9876543210',
      'international phone': '+44 20 7946 0958',
      'email': 'mail me at someone@example.com',
      'aadhaar': 'aadhaar 1234 5678 9012',
      'uhid': 'UHID: AB12345',
      'mrn': 'MRN 998877',
      'abha': 'ABHA 12-3456-7890-1234',
      'record uuid': 'report b1c2d3e4-0000-4000-8000-000000000001',
      'long number': 'sample 123456789',
      'unredacted name field': 'Patient Name: Ravi',
      'honorific name': 'Dr Rao said it was fine',
      'honorific name 2': 'as Mrs. Iyer noted',
    };
    cases.forEach((label, text) {
      test(label, () {
        expect(() => PayloadGuard.verify(text),
            throwsA(isA<PayloadRejected>()), reason: text);
      });
    });

    test('known profile names are rejected (case-insensitive, whole word)', () {
      expect(
        () => PayloadGuard.verify('how is kamala doing',
            knownNames: ['Kamala Devi', 'Kamala']),
        throwsA(isA<PayloadRejected>()),
      );
      // Generic labels are not identifiers.
      PayloadGuard.verify('how is amma doing', knownNames: ['Amma', 'You']);
    });

    test('the reason never contains the matched text', () {
      try {
        PayloadGuard.verify('call 98765 43210');
        fail('should throw');
      } on PayloadRejected catch (e) {
        expect(e.toString(), isNot(contains('98765')));
      }
    });
  });

  group('PayloadGuard accepts fact payloads', () {
    test('a full writer prompt with relative dates passes', () {
      final prompt = FactPromptBuilder.build(
        WriterRequest(
          purpose: ConsentPurpose.explain,
          profileId: 1,
          task: WriterTask.answer,
          question: 'Has my fasting glucose changed?',
          facts: glucoseFacts(),
        ),
        now: DateTime(2026, 11, 23),
      );
      PayloadGuard.verify(prompt, knownNames: ['Alex', 'Kamala']);
    });

    test('a scrubbed name field label is allowed', () {
      PayloadGuard.verify('Patient Name: [NAME_REDACTED]\nFasting Glucose 110');
    });

    test('ranges and decimals are not mistaken for dates or phones', () {
      for (final ok in [
        'HbA1c 6.8 % (printed range 4.0-5.6)',
        'TSH 3.5-10.5',
        'Platelets 250000 /uL (printed range 150000-410000)',
        'Cholesterol 195 mg/dL, 3 months ago',
        'Vitamin D 18.2 ng/mL (printed range 30-100), 2 years ago',
      ]) {
        PayloadGuard.verify(ok);
      }
    });
  });

  group('redaction', () {
    test('redactDates removes every absolute date form', () {
      final out = PayloadGuard.redactDates(
          'Collected 12/08/2026, reported 13 Aug 2026, printed 2026-08-14');
      expect(out, isNot(contains('2026')));
      PayloadGuard.verify(out);
    });

    test('QuestionDeidentifier removes names, phones, ids and dates', () {
      final q = QuestionDeidentifier.deidentify(
        "Is Kamala's glucose on 12/08/2026 bad? Dr Rao's number is 9876543210",
        knownNames: ['Kamala'],
      );
      expect(q, isNot(contains('Kamala')));
      expect(q, isNot(contains('Rao')));
      expect(q, isNot(contains('9876543210')));
      expect(q, isNot(contains('2026')));
      PayloadGuard.verify(q, knownNames: ['Kamala']);
    });
  });

  group('relativeDate (O4)', () {
    final now = DateTime(2026, 11, 23);
    test('buckets', () {
      expect(relativeDate(now, now: now), 'today');
      expect(relativeDate(DateTime(2026, 11, 22), now: now), '1 day ago');
      expect(relativeDate(DateTime(2026, 11, 13), now: now), '10 days ago');
      expect(relativeDate(DateTime(2026, 10, 30), now: now), '3 weeks ago');
      expect(relativeDate(DateTime(2026, 8, 23), now: now), '3 months ago');
      expect(relativeDate(DateTime(2025, 5, 1), now: now), '18 months ago');
      expect(relativeDate(DateTime(2023, 11, 1), now: now), '3 years ago');
      expect(relativeDate(DateTime(2027, 1, 1), now: now), 'today');
    });
  });
}
