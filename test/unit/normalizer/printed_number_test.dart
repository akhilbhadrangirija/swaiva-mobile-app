import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/normalizer/printed_number.dart';

/// One reader for numbers as a report prints them and OCR reads them
/// (`_coder/issues/008_issue_extractor-bugs-from-the-phone-photo-field-test.md`,
/// item 1).
void main() {
  group('PrintedNumber.parse', () {
    test('plain numbers', () {
      expect(PrintedNumber.parse('8.4'), 8.4);
      expect(PrintedNumber.parse('120'), 120);
      expect(PrintedNumber.parse(' 06 '), 6);
      expect(PrintedNumber.parse('-2.5'), -2.5);
    });

    test('thousands grouping, Western and Indian', () {
      expect(PrintedNumber.parse('7,800'), 7800);
      expect(PrintedNumber.parse('1,234,567'), 1234567);
      expect(PrintedNumber.parse('1,50,000'), 150000);
      expect(PrintedNumber.parse('2,50,000'), 250000);
      expect(PrintedNumber.parse('1,234.5'), 1234.5);
      expect(PrintedNumber.parse('10,500'), 10500);
    });

    test('a decimal comma: one or two digits after it', () {
      expect(PrintedNumber.parse('4,78'), 4.78);
      expect(PrintedNumber.parse('17,0'), 17.0);
      expect(PrintedNumber.parse('14,2'), 14.2);
      expect(PrintedNumber.parse('88,5'), 88.5);
      expect(PrintedNumber.parse('-0,5'), -0.5);
    });

    test('a decimal comma after a lone 0, any number of digits', () {
      expect(PrintedNumber.parse('0,17'), 0.17);
      expect(PrintedNumber.parse('0,170'), 0.17);
      expect(PrintedNumber.parse('0,05'), 0.05);
    });

    test('known trade-off: a lost digit of a grouped number reads as a '
        'decimal (D-048)', () {
      expect(PrintedNumber.parse('7,80'), 7.8);
    });

    test('not a number', () {
      expect(PrintedNumber.parse(''), isNull);
      expect(PrintedNumber.parse('Negative'), isNull);
      expect(PrintedNumber.parse('1 2'), isNull);
      expect(PrintedNumber.parse('< 0.5'), isNull);
      expect(PrintedNumber.parse('1,2345'), isNull);
      expect(PrintedNumber.parse('12a'), isNull);
    });
  });

  group('PrintedNumber.pattern inside text', () {
    List<String> numbersIn(String text) => [
      for (final m in RegExp(PrintedNumber.pattern).allMatches(text)) m[0]!,
    ];

    test('reads each printed number whole', () {
      expect(numbersIn('ABSOLUTE MONOCYTE COUNT 0,17 Low'), ['0,17']);
      expect(numbersIn('HEMOGLOBIN 14.2 13.0 - 17,0 g/dL'), [
        '14.2',
        '13.0',
        '17,0',
      ]);
      expect(numbersIn('Platelet Count 2,50,000 /cumm 1,50,000 - 4,10,000'), [
        '2,50,000',
        '1,50,000',
        '4,10,000',
      ]);
      expect(numbersIn('WBC 7,800 4,000 - 11,000'), [
        '7,800',
        '4,000',
        '11,000',
      ]);
    });

    test('a comma before a space or a word is not part of a number', () {
      expect(numbersIn('NLR = 3.3, 46.1% of'), ['3.3', '46.1']);
      expect(numbersIn('Gout, Type 2 DM'), ['2']);
    });
  });

  group('PrintedNumber.withDecimalPoints', () {
    test('turns decimal commas into points and keeps grouping', () {
      expect(PrintedNumber.withDecimalPoints('0,17'), '0.17');
      expect(PrintedNumber.withDecimalPoints('13.0 - 17,0'), '13.0 - 17.0');
      expect(
        PrintedNumber.withDecimalPoints('1,50,000 - 4,10,000'),
        '1,50,000 - 4,10,000',
      );
      expect(PrintedNumber.withDecimalPoints('7,800'), '7,800');
      expect(PrintedNumber.withDecimalPoints('< 0.5'), '< 0.5');
    });
  });
}
