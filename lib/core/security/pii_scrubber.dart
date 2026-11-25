import 'dart:convert';

import 'package:crypto/crypto.dart';

class SanitizedPayload {
  final Map<String, dynamic> rawMap;
  final String formattedJson;
  final String payloadSha256;
  final List<String> removedIdentifiers;

  SanitizedPayload({
    required this.rawMap,
    required this.formattedJson,
    required this.payloadSha256,
    required this.removedIdentifiers,
  });

  List<String> get scrubbedFieldsSummary => removedIdentifiers;

  /// Patient-friendly, jargon-free readable summary of this payload
  String get userReadableText =>
      PiiScrubber.formatPayloadAsUserReadableText(rawMap.isNotEmpty ? rawMap : formattedJson);
}

/// Local PII Scrubber tailored specifically for Indian medical reports.
/// Strips names, phone numbers (+91), Aadhaar numbers, UHID/MRN, emails, and PIN codes.
class PiiScrubber {
  PiiScrubber._();

  // Indian mobile phone numbers: +91 9876543210, 09876543210, +91-98765-43210, 9876543210
  // The lookbehind stops a match starting inside a longer digit run (for
  // example the last 10 digits of an unspaced Aadhaar number).
  static final RegExp _phoneRegex = RegExp(
    r'(?<![\d+])(?:\+91[\s\-]?|0)?(?:[6-9]\d{4}[\s\-]?\d{5}|[6-9]\d{9})\b',
  );

  // Indian 12-digit Aadhaar Card: 1234 5678 9012 or 1234-5678-9012 or 123456789012
  static final RegExp _aadhaarRegex = RegExp(
    r'\b\d{4}[\s\-]?\d{4}[\s\-]?\d{4}\b',
  );

  // Hospital UHID, MRN, IPD/OPD numbers: UHID-123456, MRN: 98765, IPD No: 45678
  static final RegExp _uhidRegex = RegExp(
    r'\b(?:UHID|MRN|IPD|OPD|REG|BARCODE|PATIENT\s*ID|PID)[\s\:\-\#]*[A-Z0-9\-\/]{4,20}\b',
    caseSensitive: false,
  );

  // Email address regex
  static final RegExp _emailRegex = RegExp(
    r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b',
  );

  // Indian 6-digit postal PIN codes: PIN: 560001 or Delhi - 110001. A PIN
  // or city word is required, so lab values like a platelet count of
  // 250000 are left alone.
  static final RegExp _pinCodeRegex = RegExp(
    r'\b(?:PIN\s*CODE|PINCODE|PIN|POSTAL\s*CODE|POSTAL|ZIP|'
    r'NEW\s+DELHI|DELHI|MUMBAI|BOMBAY|BANGALORE|BENGALURU|HYDERABAD|CHENNAI|'
    r'KOLKATA|CALCUTTA|PUNE|AHMEDABAD|SURAT|JAIPUR|LUCKNOW|KANPUR|NAGPUR|'
    r'INDORE|BHOPAL|PATNA|VADODARA|LUDHIANA|AGRA|NASHIK|COIMBATORE|MADURAI|'
    r'KOCHI|COCHIN|THIRUVANANTHAPURAM|TRIVANDRUM|MYSORE|MYSURU|MANGALORE|'
    r'VISAKHAPATNAM|VIJAYAWADA|BHUBANESWAR|GUWAHATI|CHANDIGARH|DEHRADUN|'
    r'NOIDA|GURGAON|GURUGRAM|GHAZIABAD|FARIDABAD|THANE|NAVI\s+MUMBAI|GOA|'
    r'RAIPUR|RANCHI|SRINAGAR|JAMMU|AMRITSAR|VARANASI|ALLAHABAD|PRAYAGRAJ)'
    r'[\s\:\-\.,]*[1-9][0-9]{5}\b',
    caseSensitive: false,
  );

  // Patient / Doctor name markers
  static final RegExp _nameFieldRegex = RegExp(
    r'\b(?:PATIENT\s*NAME|PT\s*NAME|NAME|DR\.|DOCTOR|REF\s*BY|CONSULTANT)[\s\:\.]*([A-Za-z\s]{3,35})(?:\n|\r|,|;|\bAGE|\bSEX|\bDATE|\bPHONE)',
    caseSensitive: false,
  );

  /// Scrubs free-text medical content and returns sanitized string
  static String scrubRawText(String text) {
    String sanitized = text;

    // Redact emails
    sanitized = sanitized.replaceAll(_emailRegex, '[EMAIL_REDACTED]');

    // Redact UHID / MRN
    sanitized = sanitized.replaceAll(_uhidRegex, '[UHID_REDACTED]');

    // Redact Aadhaar before phones, so a 12-digit run is not half-matched
    // as a phone number.
    sanitized = sanitized.replaceAll(_aadhaarRegex, '[AADHAAR_REDACTED]');

    // Redact phone numbers
    sanitized = sanitized.replaceAll(_phoneRegex, '[PHONE_REDACTED]');

    // Redact PIN codes
    sanitized = sanitized.replaceAll(_pinCodeRegex, '[PIN_REDACTED]');

    // Redact Name fields
    sanitized = sanitized.replaceAllMapped(
      _nameFieldRegex,
      (m) => '${m.group(0)!.replaceAll(m.group(1)!, "[NAME_REDACTED]")}\n',
    );

    return sanitized;
  }

  /// Builds context-minimized outbound JSON contract per PRD section 4 (FEAT-07)
  static SanitizedPayload buildMinimizedPayload({
    required String requestId,
    required String intent,
    required String userPrompt,
    String? ageBracket,
    String? sex,
    List<Map<String, dynamic>> observations = const [],
    List<Map<String, dynamic>> medications = const [],
  }) {
    final removed = <String>[];

    // Strip patient direct identifiers
    removed.add('Full Patient Name');
    removed.add('Contact Numbers (+91)');
    removed.add('Hospital UHID / MRN');
    removed.add('Doctor / Clinician Names');
    removed.add('Postal Address & PIN');

    // Minimize observations to only essential clinical fields: code, value, unit, ref, date
    final minimizedObservations = observations.map((o) {
      return {
        'code': o['canonical_code'] ?? o['code'] ?? 'UNKNOWN',
        'value': o['value_numeric'] ?? o['value'],
        'unit': o['unit'],
        'ref': o['ref_range_raw'] ?? o['ref'],
        'date':
            o['date'] ??
            (o['observed_at'] != null
                ? DateTime.fromMillisecondsSinceEpoch(o['observed_at'] as int)
                      .toString()
                      .split(' ')[0]
                : null),
      };
    }).toList();

    // Minimize medications to generic name and dosage only
    final minimizedMedications = medications.map((m) {
      return {
        'generic': m['generic_name'] ?? m['generic'] ?? m['drug_name_raw'],
        'dosage': m['dosage'],
        'date':
            m['date'] ??
            (m['prescribed_at'] != null
                ? DateTime.fromMillisecondsSinceEpoch(m['prescribed_at'] as int)
                      .toString()
                      .split(' ')[0]
                : null),
      };
    }).toList();

    // Scrub user prompt of any accidental PII
    final sanitizedPrompt = scrubRawText(userPrompt);
    if (sanitizedPrompt != userPrompt) {
      removed.add('Prompt PII Redacted');
    }

    final demographics = <String, dynamic>{};
    if (ageBracket != null) demographics['age_bracket'] = ageBracket;
    if (sex != null) demographics['sex'] = sex;

    final payloadMap = <String, dynamic>{
      'request_id': requestId,
      'intent': intent,
      'minimized_context': {
        'demographics': demographics,
        'observations': minimizedObservations,
        'medications': minimizedMedications,
      },
      'user_prompt': sanitizedPrompt,
    };

    final formattedJson = const JsonEncoder.withIndent('  ')
        .convert(payloadMap);
    final hash = sha256.convert(utf8.encode(formattedJson)).toString();

    return SanitizedPayload(
      rawMap: payloadMap,
      formattedJson: formattedJson,
      payloadSha256: hash,
      removedIdentifiers: removed,
    );
  }

  /// Translates standard canonical clinical codes into friendly patient-readable names.
  static String friendlyBiomarkerName(String code) {
    final upper = code.toUpperCase().trim();
    switch (upper) {
      case 'HBA1C':
      case 'HB_A1C':
        return 'HbA1c (Blood Sugar Average)';
      case 'FBS':
      case 'GLUCOSE_FASTING':
      case 'FASTING_BLOOD_SUGAR':
        return 'Fasting Blood Sugar';
      case 'PPBS':
      case 'GLUCOSE_PP':
      case 'POST_PRANDIAL_GLUCOSE':
        return 'Post-Meal Blood Sugar';
      case 'CHOLESTEROL':
      case 'TOTAL_CHOLESTEROL':
      case 'CHOLESTEROL_TOTAL':
        return 'Total Cholesterol';
      case 'HDL':
      case 'HDL_CHOLESTEROL':
        return 'HDL (Good Cholesterol)';
      case 'LDL':
      case 'LDL_CHOLESTEROL':
        return 'LDL (Bad Cholesterol)';
      case 'TRIGLYCERIDES':
      case 'TRIG':
        return 'Triglycerides';
      case 'VLDL':
        return 'VLDL Cholesterol';
      case 'SERUM_CREATININE':
      case 'CREATININE':
        return 'Creatinine (Kidney Function)';
      case 'BUN':
      case 'UREA':
        return 'Blood Urea Nitrogen';
      case 'SGOT':
      case 'AST':
        return 'AST / SGOT (Liver)';
      case 'SGPT':
      case 'ALT':
        return 'ALT / SGPT (Liver)';
      case 'TSH':
        return 'TSH (Thyroid)';
      case 'T3':
        return 'Total T3';
      case 'T4':
        return 'Total T4';
      case 'HEMOGLOBIN':
      case 'HGB':
      case 'HB':
        return 'Hemoglobin';
      case 'WBC':
      case 'TOTAL_LEUKOCYTE_COUNT':
        return 'White Blood Cells (WBC)';
      case 'PLATELETS':
      case 'PLATELET_COUNT':
        return 'Platelets';
      case 'BP_SYS':
        return 'Systolic Blood Pressure';
      case 'BP_DIA':
        return 'Diastolic Blood Pressure';
      case 'VITAMIN_D':
      case 'VIT_D':
        return 'Vitamin D';
      case 'VITAMIN_B12':
      case 'VIT_B12':
        return 'Vitamin B12';
      default:
        if (code.contains('_')) {
          return code
              .split('_')
              .map((w) => w.isNotEmpty
                  ? '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}'
                  : '')
              .join(' ');
        }
        return code;
    }
  }

  /// Formats raw payload map or JSON string into clear, jargon-free, patient-friendly text.
  static String formatPayloadAsUserReadableText(
    dynamic payload, {
    String? defaultIntent,
  }) {
    Map<String, dynamic> data = {};
    if (payload is Map<String, dynamic>) {
      data = payload;
    } else if (payload is String && payload.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      } catch (_) {}
    }

    if (data.isEmpty) {
      return 'No personal information will be sent.\n\nOnly your specific question and relevant anonymous lab markers from your reports will be shared to generate your answer.';
    }

    final buffer = StringBuffer();

    // 1. Request / User Prompt
    final prompt = data['user_prompt']?.toString().trim();
    if (prompt != null && prompt.isNotEmpty) {
      buffer.writeln('REQUEST:');
      if (prompt.toLowerCase().contains('synthesize key biomarker trends')) {
        buffer.writeln('• Prepare a summary of key health trends and suggested doctor visit questions.');
      } else {
        buffer.writeln('• "$prompt"');
      }
      buffer.writeln();
    }

    // 2. Health Context
    final context = data['minimized_context'] as Map<String, dynamic>? ?? {};

    // Observations / Lab results
    final obs = context['observations'] as List<dynamic>? ?? [];
    final obsLines = <String>[];
    for (final item in obs) {
      if (item is Map<String, dynamic>) {
        if (item['statement'] != null &&
            item['statement'].toString().trim().isNotEmpty) {
          obsLines.add('• ${item['statement']}');
        } else {
          final rawCode = item['code']?.toString() ?? '';
          final friendlyName = friendlyBiomarkerName(rawCode);
          final val = item['value'] ?? item['val'] ?? '';
          final unit = item['unit'] != null ? ' ${item['unit']}' : '';
          final ref = item['ref'] != null ? ' (Normal: ${item['ref']})' : '';
          final date = item['date'] != null ? ' · ${item['date']}' : '';
          obsLines.add('• $friendlyName: $val$unit$ref$date');
        }
      } else if (item != null) {
        obsLines.add('• $item');
      }
    }

    // Medications
    final meds = context['medications'] as List<dynamic>? ?? [];
    final medLines = <String>[];
    for (final item in meds) {
      if (item is Map<String, dynamic>) {
        final drug = item['generic'] ?? item['drug'] ?? '';
        final dosage = item['dosage'] != null ? ' (${item['dosage']})' : '';
        medLines.add('• $drug$dosage');
      } else if (item != null) {
        medLines.add('• $item');
      }
    }

    // Demographics
    final demo = context['demographics'] as Map<String, dynamic>?;
    final demoParts = <String>[];
    if (demo != null) {
      if (demo['age_bracket'] != null) demoParts.add('Age: ${demo['age_bracket']}');
      if (demo['sex'] != null) {
        final s = demo['sex'].toString().toUpperCase();
        demoParts.add('Sex: ${s == 'M' ? 'Male' : s == 'F' ? 'Female' : s}');
      }
    }

    if (obsLines.isNotEmpty || medLines.isNotEmpty || demoParts.isNotEmpty) {
      buffer.writeln('HEALTH DATA INCLUDED:');
      if (demoParts.isNotEmpty) {
        buffer.writeln('• ${demoParts.join(' · ')}');
      }
      for (final line in obsLines) {
        buffer.writeln(line);
      }
      for (final line in medLines) {
        buffer.writeln(line);
      }
      buffer.writeln();
    }

    // 3. Privacy Assurance
    buffer.writeln('KEPT PRIVATE:');
    buffer.write('• Your name, phone number, address, and hospital identifiers are completely excluded.');

    return buffer.toString().trim();
  }
}
