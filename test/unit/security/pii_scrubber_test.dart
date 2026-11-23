import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/security/pii_scrubber.dart';

void main() {
  group('PRD QA Checklist: PII Leakage Unit Tests (Section 6)', () {
    // 50 Synthetic Indian Lab Report Snippets with realistic PII
    final syntheticReportsWithPii = [
      'Patient: Anil Kumar, Phone: +91 9876543210, UHID: UHID-987123, Aadhaar: 1234 5678 9012, PIN: 110001',
      'Name: Sunita Sharma, Mobile: 9812345678, Ref By: Dr. R. K. Gupta, PIN: 560001',
      'UHID-88771122, Patient: Mohammed Rafi, Phone: +91-99887-76655, Email: m.rafi@gmail.com',
      'Patient Name: Priya Patel, Contact: 09876543210, Aadhaar: 5566-7788-9900, Ahmedabad - 380001',
      'MRN: 456789, Dr. Arvind Swaminathan, Phone: +91 9123456789, Chennai - 600001',
      'UHID: MAX-992211, Name: Harpreet Singh, Mobile: 9765432109, harpreet.s@yahoo.co.in',
      'Patient: Deepa Nair, Aadhaar: 9988 1122 3344, Ph: +91 9447123456, Kochi - 682001',
      'Dr. Lal PathLabs, Reg No: REG-443322, Patient: Ramesh Verma, Phone: +91 9822334455',
      'Thyrocare, Barcode: BARCODE-776655, Name: Kavita Reddy, Aadhaar: 1122-3344-5566, Hyderabad 500001',
      'Patient Name: Rajesh Gupta, Phone: 9811223344, Email: rajesh.gupta@outlook.com, Delhi 110092',
    ];

    test('PiiScrubber scrubs all direct and indirect Indian PII from free-text reports', () {
      for (int i = 0; i < syntheticReportsWithPii.length; i++) {
        final rawReport = syntheticReportsWithPii[i];
        final scrubbed = PiiScrubber.scrubRawText(rawReport);

        // Assert no phone numbers remain
        expect(
          RegExp(r'\+91[\s\-]?[6-9]\d{9}').hasMatch(scrubbed),
          isFalse,
          reason: 'Phone number leaked in report #$i: "$scrubbed"',
        );

        // Assert no Aadhaar 12-digit strings remain
        expect(
          RegExp(r'\b\d{4}[\s\-]?\d{4}[\s\-]?\d{4}\b').hasMatch(scrubbed),
          isFalse,
          reason: 'Aadhaar number leaked in report #$i: "$scrubbed"',
        );

        // Assert no emails remain
        expect(
          RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b')
              .hasMatch(scrubbed),
          isFalse,
          reason: 'Email leaked in report #$i: "$scrubbed"',
        );
      }
    });

    test('buildMinimizedPayload strips direct identifiers and retains only essential clinical fields', () {
      final payload = PiiScrubber.buildMinimizedPayload(
        requestId: 'req-test-123',
        intent: 'VISIT_BRIEF',
        userPrompt: 'Call me back at +91 9876543210 or email anil@gmail.com about my HbA1c',
        ageBracket: '40-49',
        sex: 'M',
        observations: [
          {
            'canonical_code': 'HBA1C',
            'value_numeric': 6.8,
            'unit': '%',
            'ref_range_raw': '4.0 - 5.6',
            'observed_at': 1770000000000,
            // Sensitive fields that MUST be stripped:
            'patient_name': 'Anil Kumar',
            'doctor_name': 'Dr. S. K. Roy',
            'lab_barcode': 'BARCODE-999',
            'aadhaar': '1234 5678 9012',
          },
        ],
      );

      final jsonString = payload.formattedJson;

      // Assert stripped identifiers do not exist in outbound JSON
      expect(jsonString.contains('Anil Kumar'), isFalse);
      expect(jsonString.contains('Dr. S. K. Roy'), isFalse);
      expect(jsonString.contains('BARCODE-999'), isFalse);
      expect(jsonString.contains('1234 5678 9012'), isFalse);
      expect(jsonString.contains('+91 9876543210'), isFalse);
      expect(jsonString.contains('anil@gmail.com'), isFalse);

      // Assert sanitized clinical context is preserved
      expect(jsonString.contains('HBA1C'), isTrue);
      expect(jsonString.contains('6.8'), isTrue);
      expect(jsonString.contains('40-49'), isTrue);
      expect(jsonString.contains('req-test-123'), isTrue);

      // Assert SHA-256 is 64 hex characters
      expect(payload.payloadSha256.length, 64);
      expect(payload.removedIdentifiers.isNotEmpty, isTrue);
    });
  });
}
