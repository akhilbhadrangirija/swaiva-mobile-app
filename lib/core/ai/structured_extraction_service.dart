import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../database/models/clinical_event_entry.dart';
import '../database/models/document_entry.dart';
import '../database/models/medication_entry.dart';
import '../database/models/observation_entry.dart';
import '../normalizer/biomarker_dictionary.dart';
import '../normalizer/ocr_token_verifier.dart';

class ExtractionResult {
  final DocType docType;
  final String? providerName;
  final int? reportDate;
  final List<ObservationEntry> observations;
  final List<MedicationEntry> medications;
  final List<ClinicalEventEntry> clinicalEvents;
  final ProcessingStatus finalStatus;

  ExtractionResult({
    required this.docType,
    this.providerName,
    this.reportDate,
    required this.observations,
    required this.medications,
    required this.clinicalEvents,
    required this.finalStatus,
  });
}

/// Service processing raw OCR text into structured, normalized, and verified clinical facts.
class StructuredExtractionService {
  final BiomarkerDictionary dictionary;
  final Uuid _uuid;

  StructuredExtractionService({required this.dictionary, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  /// Processes raw OCR text and structured on-device LLM output JSON (or fallback regex extraction)
  ExtractionResult processDocumentExtraction({
    required String docId,
    required String rawOcrText,
    required Map<String, dynamic> rawExtractionJson,
    int? fallbackReportDate,
  }) {
    final docTypeStr = rawExtractionJson['doc_type'] as String? ?? 'LAB_REPORT';
    final docType = DocType.fromString(docTypeStr);
    final providerName = rawExtractionJson['provider_name'] as String?;

    int? reportDate;
    final reportDateRaw = rawExtractionJson['report_date'] as String?;
    if (reportDateRaw != null) {
      reportDate = DateTime.tryParse(reportDateRaw)?.millisecondsSinceEpoch;
    }
    reportDate ??= fallbackReportDate ?? DateTime.now().millisecondsSinceEpoch;

    bool hasLowConfidence = false;

    // 1. Process Observations
    final rawObsList = rawExtractionJson['observations'] as List? ?? [];
    final processedObservations = <ObservationEntry>[];

    for (final item in rawObsList) {
      final map = item as Map<String, dynamic>;
      final rawTestName = map['raw_test_name'] as String? ?? 'Unknown Test';
      final valNumeric = (map['value_numeric'] as num?)?.toDouble();
      final valText =
          map['value_text']?.toString() ?? valNumeric?.toString() ?? '';
      final rawUnit = map['unit'] as String?;
      final rawRange = map['ref_range_raw'] as String?;
      final pageNum = map['page_num'] as int? ?? 1;
      final rawConfidence = (map['confidence'] as num?)?.toDouble() ?? 0.85;

      // Coordinate Bounding Box
      String bboxJson = '[0.0, 0.0, 1.0, 1.0]';
      if (map['bbox'] != null) {
        bboxJson = jsonEncode(map['bbox']);
      }

      // Step A: Canonical Code Mapping
      final canonicalCode =
          dictionary.matchCanonicalCode(rawTestName) ??
          rawTestName.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '_');

      // Step B: Unit Standardization
      final standardizedUnit = dictionary.standardizeUnit(rawUnit);

      // Step C: Reference Range Parsing
      final parsedRange = dictionary.parseReferenceRange(rawRange);
      final refLow =
          parsedRange.low ?? dictionary.getDefinition(canonicalCode)?.refLow;
      final refHigh =
          parsedRange.high ?? dictionary.getDefinition(canonicalCode)?.refHigh;

      // Step D: Deterministic Abnormal Flag Calculation
      final abnormalFlag = dictionary.computeAbnormalFlag(
        value: valNumeric,
        refLow: refLow,
        refHigh: refHigh,
      );

      // Step E: Numeric OCR Token Cross-Verification
      final tokenVerification = OcrTokenVerifier.verifyNumericToken(
        valueNumeric: valNumeric,
        valueText: valText,
        rawOcrText: rawOcrText,
        originalConfidence: rawConfidence,
      );

      if (tokenVerification.needsReview) {
        hasLowConfidence = true;
      }

      processedObservations.add(
        ObservationEntry(
          id: _uuid.v4(),
          docId: docId,
          canonicalCode: canonicalCode,
          rawTestName: rawTestName,
          valueNumeric: valNumeric,
          valueText: valText,
          unit: standardizedUnit.isNotEmpty ? standardizedUnit : null,
          refRangeLow: refLow,
          refRangeHigh: refHigh,
          refRangeRaw: rawRange,
          abnormalFlag: abnormalFlag,
          observedAt: reportDate,
          pageNum: pageNum,
          bboxJson: bboxJson,
          confidence: tokenVerification.adjustedConfidence,
          isUserVerified: false,
        ),
      );
    }

    // 2. Process Medications
    final rawMedsList = rawExtractionJson['medications'] as List? ?? [];
    final processedMedications = <MedicationEntry>[];

    for (final item in rawMedsList) {
      final map = item as Map<String, dynamic>;
      final drugName = map['drug_name_raw'] as String? ?? 'Medication';
      final generic = map['generic_name'] as String?;
      final dosage = map['dosage'] as String?;
      final freq = map['frequency'] as String?;
      final duration = map['duration_days'] as int?;
      final pageNum = map['page_num'] as int? ?? 1;
      final confidence = (map['confidence'] as num?)?.toDouble() ?? 0.85;

      String bboxJson = '[0.0, 0.0, 1.0, 1.0]';
      if (map['bbox'] != null) {
        bboxJson = jsonEncode(map['bbox']);
      }

      processedMedications.add(
        MedicationEntry(
          id: _uuid.v4(),
          docId: docId,
          drugNameRaw: drugName,
          genericName: generic,
          dosage: dosage,
          frequency: freq,
          durationDays: duration,
          prescribedAt: reportDate,
          pageNum: pageNum,
          bboxJson: bboxJson,
          confidence: confidence,
        ),
      );
    }

    // 3. Process Clinical Events
    final rawEventsList = rawExtractionJson['clinical_events'] as List? ?? [];
    final processedEvents = <ClinicalEventEntry>[];

    for (final item in rawEventsList) {
      final map = item as Map<String, dynamic>;
      final eventTypeStr = map['event_type'] as String? ?? 'FINDING';
      final eventType = ClinicalEventType.fromString(eventTypeStr);
      final summary = map['summary_text'] as String? ?? '';
      final pageNum = map['page_num'] as int? ?? 1;
      final confidence = (map['confidence'] as num?)?.toDouble() ?? 0.85;

      String bboxJson = '[0.0, 0.0, 1.0, 1.0]';
      if (map['bbox'] != null) {
        bboxJson = jsonEncode(map['bbox']);
      }

      processedEvents.add(
        ClinicalEventEntry(
          id: _uuid.v4(),
          docId: docId,
          eventType: eventType,
          summaryText: summary,
          eventDate: reportDate,
          pageNum: pageNum,
          bboxJson: bboxJson,
          confidence: confidence,
        ),
      );
    }

    final finalStatus = hasLowConfidence
        ? ProcessingStatus.needsReview
        : ProcessingStatus.verified;

    return ExtractionResult(
      docType: docType,
      providerName: providerName,
      reportDate: reportDate,
      observations: processedObservations,
      medications: processedMedications,
      clinicalEvents: processedEvents,
      finalStatus: finalStatus,
    );
  }
}
