import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../app/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/models/clinical_event_entry.dart';
import '../../../core/database/models/medication_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../trends/domain/trend_calculator.dart';

enum BriefTimeframe {
  last3Months(90),
  last6Months(180),
  last1Year(365),
  allTime(3650);

  final int days;
  const BriefTimeframe(this.days);
}

class VisitBriefData {
  final BriefTimeframe timeframe;
  final List<BiomarkerTrendSummary> abnormalTrends;
  final List<ObservationEntry> abnormalObservations;
  final List<MedicationEntry> medications;
  final List<ClinicalEventEntry> clinicalEvents;
  final List<String> clarifyingQuestions;
  final int generatedAt;

  /// Up to three questions written by the AI from the brief's facts, already
  /// checked (numbers, citations) and cited. Empty when not allowed or not
  /// available; the rest of the brief is a template filled from SQL.
  final List<String> aiQuestions;

  /// Whose brief this is (shown on the PDF the user shares).
  final String? profileName;

  VisitBriefData({
    required this.timeframe,
    required this.abnormalTrends,
    required this.abnormalObservations,
    required this.medications,
    required this.clinicalEvents,
    required this.clarifyingQuestions,
    required this.generatedAt,
    this.aiQuestions = const [],
    this.profileName,
  });

  VisitBriefData copyWith({List<String>? aiQuestions, String? profileName}) =>
      VisitBriefData(
        timeframe: timeframe,
        abnormalTrends: abnormalTrends,
        abnormalObservations: abnormalObservations,
        medications: medications,
        clinicalEvents: clinicalEvents,
        clarifyingQuestions: clarifyingQuestions,
        generatedAt: generatedAt,
        aiQuestions: aiQuestions ?? this.aiQuestions,
        profileName: profileName ?? this.profileName,
      );
}

/// Service building deterministic doctor consultation summaries and generating offline A4 PDFs.
class VisitBriefService {
  final AppDatabase db;

  /// The brief is built only from this profile's records.
  final int profileId;

  VisitBriefService({required this.db, required this.profileId});

  /// Aggregates recent records across [timeframe] and generates clarifying questions
  VisitBriefData buildBrief({
    BriefTimeframe timeframe = BriefTimeframe.last6Months,
  }) {
    final now = DateTime.now();
    final cutoffMillis = now
        .subtract(Duration(days: timeframe.days))
        .millisecondsSinceEpoch;

    // 1. Gather all observations in timeframe
    final allDocs = db.getAllDocuments(profileId: profileId);
    final allObs = allDocs
        .expand((d) => db.getObservationsForDocument(d.id, profileId: profileId))
        .where((o) => o.observedAt >= cutoffMillis)
        .toList();

    // 2. Compute trends for abnormal or longitudinal markers
    final allTrends = TrendCalculator.computeTrends(allObs, minCount: 2);
    final abnormalTrends = allTrends.where((t) {
      final flag = t.latestObservation.abnormalFlag;
      return flag == AbnormalFlag.high ||
          flag == AbnormalFlag.low ||
          flag == AbnormalFlag.abnormal;
    }).toList();

    final abnormalSingleObs = allObs.where((o) {
      final isAbnormal =
          o.abnormalFlag == AbnormalFlag.high ||
          o.abnormalFlag == AbnormalFlag.low ||
          o.abnormalFlag == AbnormalFlag.abnormal;
      final isInTrends = abnormalTrends.any(
        (t) => t.canonicalCode == o.canonicalCode,
      );
      return isAbnormal && !isInTrends;
    }).toList();

    // 3. Gather medications
    final meds = db.getAllMedications(profileId: profileId, sinceTimestamp: cutoffMillis);

    // 4. Gather clinical events
    final events = allDocs
        .expand((d) => db.getClinicalEventsForDocument(d.id, profileId: profileId))
        .where((e) => e.eventDate >= cutoffMillis)
        .toList();

    // 5. Generate 3-5 clarifying clinician questions deterministically
    final questions = <String>[];

    for (final trend in abnormalTrends.take(3)) {
      final latest = trend.latestObservation;
      final prev = trend.previousObservation;
      if (prev != null && trend.deltaFromPrevious != null) {
        final dir = trend.deltaFromPrevious! < 0 ? 'decreased' : 'increased';
        questions.add(
          'My ${trend.testName} $dir from ${prev.valueNumeric} to ${latest.valueNumeric} ${latest.unit ?? ""}; '
          'is this within our desired target range for my health goals?',
        );
      } else {
        questions.add(
          'My ${trend.testName} is currently ${latest.valueNumeric} ${latest.unit ?? ""} '
          '(reference: ${trend.refLow ?? ""} - ${trend.refHigh ?? ""}); what lifestyle or management steps are recommended?',
        );
      }
    }

    if (meds.isNotEmpty && questions.length < 4) {
      final medNames = meds.take(2).map((m) => m.drugNameRaw).join(' and ');
      questions.add(
        'Are my current prescriptions ($medNames) still appropriate, or should we adjust timing or follow-ups?',
      );
    }

    if (questions.isEmpty) {
      questions.add(
        'What preventive screenings or baseline tests should I schedule next based on my profile?',
      );
    }

    return VisitBriefData(
      timeframe: timeframe,
      abnormalTrends: abnormalTrends,
      abnormalObservations: abnormalSingleObs,
      medications: meds,
      clinicalEvents: events,
      clarifyingQuestions: questions,
      generatedAt: now.millisecondsSinceEpoch,
    );
  }

  /// Generates a publication-grade, single-page vector A4 PDF using pure Dart pdf package
  Future<Uint8List> generatePdfBytes(VisitBriefData brief) async {
    final pdf = pw.Document();
    final dateFormat = DateFormat('dd MMM yyyy');
    final generatedDateStr = dateFormat.format(
      DateTime.fromMillisecondsSinceEpoch(brief.generatedAt),
    );

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'SWAIVA CLINICAL VISIT BRIEF',
                        style: const pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.teal800,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Source-Cited Health Record Summary for Doctor Consultation',
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                      if (brief.profileName != null)
                        pw.Text(
                          'Prepared for: ${brief.profileName}',
                          style: const pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey800,
                          ),
                        ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'Date: $generatedDateStr',
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.Text(
                        'Timeframe: ${brief.timeframe.name}',
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              pw.Divider(thickness: 1.5, color: PdfColors.teal700),
              pw.SizedBox(height: 8),

              // Section 1: Out-of-Range & Longitudinal Biomarkers
              pw.Text(
                '1. KEY BIOMARKER TRENDS & OUT-OF-RANGE OBSERVATIONS',
                style: const pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.teal900,
                ),
              ),
              pw.SizedBox(height: 4),

              if (brief.abnormalTrends.isNotEmpty ||
                  brief.abnormalObservations.isNotEmpty)
                pw.TableHelper.fromTextArray(
                  border: pw.TableBorder.all(
                    color: PdfColors.grey300,
                    width: 0.5,
                  ),
                  headerStyle: const pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.black,
                  ),
                  headerDecoration: const pw.BoxDecoration(
                    color: PdfColors.grey100,
                  ),
                  cellStyle: const pw.TextStyle(fontSize: 8.5),
                  cellPadding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  headers: [
                    'Test Name',
                    'Latest Value',
                    'Reference Range',
                    'Prior / Delta',
                    'Status',
                  ],
                  data: [
                    ...brief.abnormalTrends.map((t) {
                      final latest = t.latestObservation;
                      final delta = t.deltaFromPrevious;
                      final pct = t.percentChangeFromPrevious;
                      // The percent change is null when the previous value
                      // was 0; show the delta alone then.
                      final deltaStr = delta != null
                          ? '${delta > 0 ? "+" : ""}${delta.toStringAsFixed(1)}'
                                '${pct != null ? ' (${pct.toStringAsFixed(1)}%)' : ''}'
                          : 'Single';
                      return [
                        t.testName,
                        '${latest.valueNumeric} ${latest.unit ?? ""}',
                        '${t.refLow ?? ""} - ${t.refHigh ?? ""}',
                        deltaStr,
                        latest.abnormalFlag.value,
                      ];
                    }),
                    ...brief.abnormalObservations.map((o) {
                      return [
                        o.rawTestName,
                        '${o.valueText} ${o.unit ?? ""}',
                        o.refRangeRaw ?? '-',
                        'Single reading',
                        o.abnormalFlag.value,
                      ];
                    }),
                  ],
                )
              else
                pw.Text(
                  'No out-of-range observations recorded in this timeframe.',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey600,
                  ),
                ),

              pw.SizedBox(height: 12),

              // Section 2: Active Medications
              pw.Text(
                '2. DOCUMENTED MEDICATIONS & PRESCRIPTIONS',
                style: const pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.teal900,
                ),
              ),
              pw.SizedBox(height: 4),
              if (brief.medications.isNotEmpty)
                pw.Bullet(
                  text: brief.medications
                      .map(
                        (m) =>
                            '${m.drugNameRaw} (${m.dosage ?? "dosage unstated"}, ${m.frequency ?? ""})',
                      )
                      .join(', '),
                  style: const pw.TextStyle(fontSize: 9),
                )
              else
                pw.Text(
                  'No recent medication records found.',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey600,
                  ),
                ),

              pw.SizedBox(height: 12),

              // Section 3: Clinical Findings
              if (brief.clinicalEvents.isNotEmpty) ...[
                pw.Text(
                  '3. CLINICAL FINDINGS & IMPRESSIONS',
                  style: const pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.teal900,
                  ),
                ),
                pw.SizedBox(height: 4),
                ...brief.clinicalEvents
                    .take(3)
                    .map(
                      (e) => pw.Bullet(
                        text: '[${e.eventType.value}] ${e.summaryText}',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    ),
                pw.SizedBox(height: 12),
              ],

              // Section 4: Suggested Clarifying Questions
              pw.Text(
                '4. PREPARED QUESTIONS FOR YOUR CLINICIAN',
                style: const pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.teal900,
                ),
              ),
              pw.SizedBox(height: 4),
              ...brief.clarifyingQuestions.map(
                (q) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '- ',
                        style: const pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 10,
                          color: PdfColors.teal800,
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          q,
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (brief.aiQuestions.isNotEmpty) ...[
                pw.SizedBox(height: 8),
                pw.Text(
                  '5. QUESTIONS SUGGESTED BY AI FROM THESE RESULTS',
                  style: const pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.teal900,
                  ),
                ),
                pw.SizedBox(height: 4),
                ...brief.aiQuestions.map(
                  (q) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.Text('- $q', style: const pw.TextStyle(fontSize: 9)),
                  ),
                ),
              ],

              pw.Spacer(),

              // Footer: Disclaimer & Non-SaMD boundary
              pw.Container(
                padding: const pw.EdgeInsets.all(6),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  AppConstants.generalSafetyDisclaimer,
                  style: const pw.TextStyle(
                    fontSize: 7.5,
                    color: PdfColors.grey600,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  /// Exports PDF bytes to temporary file for sharing/printing
  Future<File> exportPdfToFile(VisitBriefData brief) async {
    final bytes = await generatePdfBytes(brief);
    final tempDir = await getTemporaryDirectory();
    final file = File(
      p.join(tempDir.path, 'swaiva_visit_brief_${brief.generatedAt}.pdf'),
    );
    await file.writeAsBytes(bytes);
    return file;
  }
}
