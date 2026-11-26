import '../../../core/database/models/consent_record.dart';

/// Plain-language notice text per purpose (spec flow 5: data sent, purpose,
/// provider, how to turn it off).
class PurposeCopy {
  final String title;
  final String switchLabel;
  final String whatFor;
  final List<String> dataSent;

  /// Who receives it; defaults to [provider] (Gemini).
  final String receiver;

  /// What is never sent; defaults to [neverSent].
  final List<String> notSent;

  /// How to stop; defaults to [howToTurnOff].
  final String turnOff;

  /// Short forms for the notice cards; the long forms above stay in the
  /// notice's info sheet, so nothing that is promised is dropped.
  final List<String> dataSentShort;
  final String receiverShort;
  final String turnOffShort;

  const PurposeCopy({
    required this.title,
    required this.switchLabel,
    required this.whatFor,
    required this.dataSent,
    this.receiver = provider,
    this.notSent = neverSent,
    this.turnOff = howToTurnOff,
    required this.dataSentShort,
    this.receiverShort = 'Google (Gemini)',
    this.turnOffShort = 'Turn off in Privacy Center. Stops at once.',
  });

  static const String provider = 'Google (Gemini, through Firebase AI Logic)';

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
      dataSentShort: ['Report text, personal details removed first'],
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
      dataSentShort: [
        'Your question, identity removed',
        'Test, value, unit, range, how long ago',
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
      dataSentShort: ['Test, value, unit, range, how long ago'],
    ),
    ConsentPurpose.shareAlerts => const PurposeCopy(
      title: 'Share alerts with your family member',
      switchLabel: 'Share alerts',
      whatFor:
          'When you save a report with a result outside the range printed on '
          'it, your paired family member gets a short alert on their phone.',
      dataSent: [
        'Which test is outside its printed range, and whether it is above '
            'or below',
        'That it was a lab report, and how long ago (for example "today")',
      ],
      dataSentShort: [
        'Which test is above or below its range',
        'Lab report, how long ago',
      ],
      receiverShort: 'Your family member',
      receiver:
          'Your paired family member only, through Firebase (Google). Alerts '
          'are deleted from Firebase once their phone receives them, or after '
          '7 days.',
      notSent: [
        'test values',
        'names',
        'phone numbers',
        'hospital or ID numbers',
        'exact dates',
        'your report files',
      ],
      turnOff:
          'Turn "Share alerts" off, or unpair, in Family. New alerts stop at '
          'once.',
      turnOffShort: 'Turn off, or unpair, in Family. Stops at once.',
    ),
  };

  /// The one line the UI uses to describe alerts. Alerts are not encrypted
  /// in this demo, so never call them that.
  static const String alertsLine =
      'Alerts show which test is outside its printed range, never the value.';
}
