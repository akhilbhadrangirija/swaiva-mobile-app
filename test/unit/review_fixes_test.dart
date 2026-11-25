import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/pii_scrubber.dart';
import 'package:swaiva_app/features/extraction/domain/observation_edit.dart';

ObservationEntry _obs({
  String valueText = '95',
  double? value = 95,
  String? ref = '70 - 100',
  double? low = 70,
  double? high = 100,
  AbnormalFlag flag = AbnormalFlag.normal,
}) => ObservationEntry(
  id: 'o1',
  docId: 'd1',
  canonicalCode: 'GLUCOSE_FASTING',
  rawTestName: 'Fasting Blood Sugar',
  valueNumeric: value,
  valueText: valueText,
  unit: 'mg/dL',
  refRangeLow: low,
  refRangeHigh: high,
  refRangeRaw: ref,
  abnormalFlag: flag,
  observedAt: 0,
  pageNum: 1,
  bboxJson: '[0,0,1,1]',
  confidence: 0.7,
);

void main() {
  group('Review screen edits (ObservationEdit)', () {
    ObservationEntry edit(ObservationEntry o, {String? value, String? ref}) =>
        ObservationEdit.apply(
          o,
          valueText: value ?? o.valueText,
          unit: o.unit ?? '',
          testName: o.rawTestName,
          refRange: ref ?? o.refRangeRaw ?? '',
        );

    test('editing the value recomputes the flag', () {
      final e = edit(_obs(), value: '130');
      expect(e.valueNumeric, 130);
      expect(e.abnormalFlag, AbnormalFlag.high);
      expect(e.isUserVerified, isTrue);
    });

    test('editing the range recomputes the bounds and the flag', () {
      final e = edit(_obs(), ref: '< 90');
      expect(e.refRangeLow, isNull);
      expect(e.refRangeHigh, 90);
      expect(e.abnormalFlag, AbnormalFlag.high);
    });

    test('value parse keeps minus signs and refuses joined digits', () {
      expect(ObservationEdit.parseValue('-2.5'), -2.5);
      expect(ObservationEdit.parseValue('1,20,000'), 120000);
      expect(ObservationEdit.parseValue('< 0.5'), 0.5);
      expect(ObservationEdit.parseValue('1 2'), isNull);
      expect(ObservationEdit.parseValue('Negative'), isNull);
    });

    test('a non-numeric value clears the old number', () {
      final e = edit(_obs(), value: 'Negative');
      expect(e.valueNumeric, isNull);
      expect(e.abnormalFlag, AbnormalFlag.unknown);
    });

    test('no edits keep the report flag', () {
      final e = edit(_obs(flag: AbnormalFlag.abnormal));
      expect(e.abnormalFlag, AbnormalFlag.abnormal);
    });
  });

  group('Unit standardization', () {
    final dict = BiomarkerDictionary.fromJsonString(
      File('assets/data/biomarker_dictionary.json').readAsStringSync(),
    );

    test('mmol/L stays mmol/L; mEq/L stays mEq/L', () {
      expect(dict.standardizeUnit('mmol/l'), 'mmol/L');
      expect(dict.standardizeUnit('MEQ/L'), 'mEq/L');
    });

    test('micro sign spelling of µIU/mL is recognised', () {
      expect(dict.standardizeUnit('µIU/mL'), 'μIU/mL');
    });
  });

  group('PII scrubber', () {
    test('six-digit lab values without a PIN or city word are kept', () {
      const text = 'Platelet Count: 250000 /cumm';
      expect(PiiScrubber.scrubRawText(text), contains('250000'));
    });

    test('PIN codes after a PIN or city word are removed', () {
      for (final t in [
        'PIN: 560001',
        'Delhi - 110092',
        'Ahmedabad - 380001',
        'Kochi 682001',
      ]) {
        expect(
          PiiScrubber.scrubRawText(t),
          contains('[PIN_REDACTED]'),
          reason: t,
        );
      }
    });

    test('an unspaced Aadhaar is not half-matched as a phone', () {
      final out = PiiScrubber.scrubRawText('Aadhaar 987654321098');
      expect(out, contains('[AADHAAR_REDACTED]'));
      expect(out, isNot(contains('PHONE')));
      expect(out, isNot(contains('98')));
    });

    test('a phone inside a longer digit run is not matched', () {
      expect(
        PiiScrubber.scrubRawText('Ref 12345698765432109'),
        isNot(contains('PHONE')),
      );
    });

    test('phones with +91, 0 or no prefix are removed', () {
      for (final t in ['+91 9876543210', '09876543210', 'Ph 9876543210']) {
        final out = PiiScrubber.scrubRawText(t);
        expect(out, contains('[PHONE_REDACTED]'), reason: t);
        expect(out, isNot(contains('9876543210')), reason: t);
      }
    });
  });
}
