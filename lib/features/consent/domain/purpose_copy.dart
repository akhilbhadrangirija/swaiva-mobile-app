import '../../../core/database/models/consent_record.dart';

/// Plain-language notice text per purpose (spec flow 5: data sent, purpose,
/// provider, how to turn it off).
class PurposeCopy {
  final String title;
  final String switchLabel;
  final String whatFor;
  final List<String> dataSent;

  const PurposeCopy({
    required this.title,
    required this.switchLabel,
    required this.whatFor,
    required this.dataSent,
  });

  static const String provider =
      'Google (Gemini, through Firebase AI Logic)';

  static const List<String> neverSent = [
    'names',
    'phone numbers',
    'hospital or ID numbers',
    'exact dates',
    'your report files',
  ];

  static const String howToTurnOff =
      'Turn this off any time in Privacy Center. It stops at once, and every '
      'call that was made is listed there.';

  static PurposeCopy of(ConsentPurpose p) => switch (p) {
    ConsentPurpose.readReport => const PurposeCopy(
      title: 'Read a report with Google AI',
      switchLabel: 'Read a report',
      whatFor:
          'Turn the text of a report you add into test results you can check '
          'before saving.',
      dataSent: [
        'The report text after names, phone numbers, ID numbers and dates '
            'are removed on this phone',
      ],
    ),
    ConsentPurpose.explain => const PurposeCopy(
      title: 'Explain results with Google AI',
      switchLabel: 'Explain results',
      whatFor: 'Write a plain-language answer to your question.',
      dataSent: [
        'Your question, with names and numbers that identify you removed',
        'The test results it is about: test, value, unit, printed range and '
            'how long ago (for example "3 months ago")',
      ],
    ),
    ConsentPurpose.visitBrief => const PurposeCopy(
      title: 'Suggest doctor questions with Google AI',
      switchLabel: 'Visit brief',
      whatFor: 'Suggest up to three questions to ask at your next visit.',
      dataSent: [
        'The test results in the brief: test, value, unit, printed range and '
            'how long ago',
      ],
    ),
  };
}
