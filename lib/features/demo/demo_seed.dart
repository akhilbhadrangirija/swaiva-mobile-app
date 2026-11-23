import 'dart:convert';

import 'package:pdf/widgets.dart' as pw;
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/database/models/document_entry.dart';
import '../../core/database/models/medication_entry.dart';
import '../../core/database/models/observation_entry.dart';
import '../../core/database/models/profile_entry.dart';
import '../../core/security/encrypted_vault.dart';
import '../extraction/domain/draft_result.dart';
import '../extraction/domain/draft_saver.dart';

/// One fictional test row.
class DemoResult {
  final String code;
  final String name;
  final String value;
  final String unit;
  final String range;
  const DemoResult(this.code, this.name, this.value, this.unit, this.range);
}

/// One fictional report, dated relative to "now".
class DemoReport {
  final String title;
  final String lab;
  final int daysAgo;
  final List<DemoResult> results;
  final String note;
  final List<String> medications;
  const DemoReport({
    required this.title,
    required this.lab,
    required this.daysAgo,
    required this.results,
    this.note = '',
    this.medications = const [],
  });
}

/// Fictional demo data for both profiles (spec: "the 95, 104, 110 glucose
/// series for the parent"). Every lab, name and value here is invented.
class DemoSeed {
  DemoSeed._();

  static const String parentName = 'Amma';

  static const List<DemoReport> selfReports = [
    DemoReport(
      title: 'Northwind Diagnostics · Annual panel',
      lab: 'Northwind Diagnostics',
      daysAgo: 270,
      results: [
        DemoResult('HBA1C', 'HbA1c', '5.4', '%', '4.0-5.6'),
        DemoResult('GLUCOSE_FASTING', 'Fasting Glucose', '88', 'mg/dL', '70-100'),
        DemoResult('CHOLESTEROL_TOTAL', 'Total Cholesterol', '212', 'mg/dL', '< 200'),
        DemoResult('VITAMIN_D', 'Vitamin D (25-OH)', '18', 'ng/mL', '30-100'),
        DemoResult('TSH', 'TSH', '2.1', 'uIU/mL', '0.4-4.0'),
      ],
      note: 'Vitamin D low. Cholesterol mildly raised. Review diet and recheck.',
    ),
    DemoReport(
      title: 'Bluepeak Labs · Follow-up',
      lab: 'Bluepeak Labs',
      daysAgo: 120,
      results: [
        DemoResult('HBA1C', 'HbA1c', '5.5', '%', '4.0-5.6'),
        DemoResult('GLUCOSE_FASTING', 'Fasting Glucose', '91', 'mg/dL', '70-100'),
        DemoResult('CHOLESTEROL_TOTAL', 'Total Cholesterol', '198', 'mg/dL', '< 200'),
        DemoResult('VITAMIN_D', 'Vitamin D (25-OH)', '26', 'ng/mL', '30-100'),
        DemoResult('HEMOGLOBIN', 'Hemoglobin', '13.9', 'g/dL', '13.0-17.0'),
      ],
      note: 'Advised vitamin D supplementation, weekly.',
      medications: ['Vitamin D3 60000 IU weekly'],
    ),
    DemoReport(
      title: 'Northwind Diagnostics · Lipid and vitamin check',
      lab: 'Northwind Diagnostics',
      daysAgo: 30,
      results: [
        DemoResult('GLUCOSE_FASTING', 'Fasting Glucose', '86', 'mg/dL', '70-100'),
        DemoResult('CHOLESTEROL_TOTAL', 'Total Cholesterol', '189', 'mg/dL', '< 200'),
        DemoResult('LDL_CHOLESTEROL', 'LDL Cholesterol', '118', 'mg/dL', '< 100'),
        DemoResult('VITAMIN_D', 'Vitamin D (25-OH)', '34', 'ng/mL', '30-100'),
      ],
      note: 'Ultrasound abdomen: no abnormality detected.',
    ),
  ];

  static const List<DemoReport> parentReports = [
    DemoReport(
      title: 'Riverside Clinical Lab · Sugar and kidney panel',
      lab: 'Riverside Clinical Lab',
      daysAgo: 300,
      results: [
        DemoResult('GLUCOSE_FASTING', 'Fasting Glucose', '95', 'mg/dL', '70-100'),
        DemoResult('HBA1C', 'HbA1c', '5.9', '%', '4.0-5.6'),
        DemoResult('CREATININE', 'Serum Creatinine', '0.9', 'mg/dL', '0.6-1.1'),
      ],
      note: 'Fasting sugar within range. HbA1c slightly above range.',
    ),
    DemoReport(
      title: 'Riverside Clinical Lab · Diabetes screening',
      lab: 'Riverside Clinical Lab',
      daysAgo: 180,
      results: [
        DemoResult('GLUCOSE_FASTING', 'Fasting Glucose', '104', 'mg/dL', '70-100'),
        DemoResult('HBA1C', 'HbA1c', '6.1', '%', '4.0-5.6'),
        DemoResult('TSH', 'TSH', '3.8', 'uIU/mL', '0.4-4.0'),
      ],
      note: 'Impaired fasting glucose. Lifestyle advice given.',
    ),
    DemoReport(
      title: 'Riverside Clinical Lab · Follow-up panel',
      lab: 'Riverside Clinical Lab',
      daysAgo: 60,
      results: [
        DemoResult('GLUCOSE_FASTING', 'Fasting Glucose', '110', 'mg/dL', '70-100'),
        DemoResult('HBA1C', 'HbA1c', '6.3', '%', '4.0-5.6'),
        DemoResult('CHOLESTEROL_TOTAL', 'Total Cholesterol', '224', 'mg/dL', '< 200'),
        DemoResult('CREATININE', 'Serum Creatinine', '1.0', 'mg/dL', '0.6-1.1'),
      ],
      note: 'Ultrasound abdomen: mild fatty liver. Started metformin.',
      medications: ['Metformin 500 mg twice daily'],
    ),
  ];

  /// Seeds both profiles, creating the parent profile if needed. A profile
  /// that already has documents is left untouched.
  static Future<void> seedBoth({
    required AppDatabase db,
    required EncryptedVault vault,
    DateTime? now,
  }) async {
    if (db.getProfile(ProfileIds.parent) == null) {
      db.insertParentProfile(parentName);
    }
    await seedProfile(
      db: db, vault: vault, profileId: ProfileIds.self, reports: selfReports, now: now);
    await seedProfile(
      db: db, vault: vault, profileId: ProfileIds.parent, reports: parentReports, now: now);
  }

  static Future<void> seedProfile({
    required AppDatabase db,
    required EncryptedVault vault,
    required int profileId,
    required List<DemoReport> reports,
    DateTime? now,
    Uuid uuid = const Uuid(),
  }) async {
    if (db.getAllDocuments(profileId: profileId).isNotEmpty) return;
    final ref = now ?? DateTime.now();
    for (final r in reports) {
      final at = DateTime(ref.year, ref.month, ref.day)
          .subtract(Duration(days: r.daysAgo));
      final ms = at.millisecondsSinceEpoch;
      final id = uuid.v4();
      final path = await vault.encryptAndSaveBytes(
        plainBytes: await _pdf(r, at),
        relativePath: 'documents/$id.enc',
      );
      db.insertDocument(
        DocumentEntry(
          id: id,
          title: r.title,
          docType: DocType.labReport,
          encryptedFilePath: path,
          mimeType: 'application/pdf',
          providerName: r.lab,
          reportDate: ms,
          importedAt: ms,
          processingStatus: ProcessingStatus.verified,
        ),
        profileId: profileId,
      );
      db.insertObservations([
        for (var i = 0; i < r.results.length; i++)
          _observation(id, r.results[i], ms, i, uuid),
      ], profileId: profileId);
      if (r.medications.isNotEmpty) {
        db.insertMedications([
          for (final m in r.medications)
            MedicationEntry(
              id: uuid.v4(),
              docId: id,
              drugNameRaw: m,
              genericName: m.split(' ').first,
              dosage: m.split(' ').skip(1).join(' '),
              prescribedAt: ms,
              pageNum: 1,
              bboxJson: '[0.1, 0.8, 0.9, 0.84]',
              confidence: 1.0,
              isUserVerified: true,
            ),
        ], profileId: profileId);
      }
      db.insertReportText(reportId: id, body: _text(r), profileId: profileId);
    }
  }

  static ObservationEntry _observation(
    String docId,
    DemoResult d,
    int ms,
    int row,
    Uuid uuid,
  ) {
    final (low, high) = DraftResult.parseRange(d.range);
    final value = double.tryParse(d.value);
    final top = 0.30 + row * 0.06;
    return ObservationEntry(
      id: uuid.v4(),
      docId: docId,
      canonicalCode: d.code,
      rawTestName: d.name,
      valueNumeric: value,
      valueText: d.value,
      unit: d.unit,
      refRangeLow: low,
      refRangeHigh: high,
      refRangeRaw: d.range,
      abnormalFlag: DraftSaver.flagFor(value, low, high),
      observedAt: ms,
      pageNum: 1,
      bboxJson: jsonEncode([0.08, top, 0.92, top + 0.045]),
      confidence: 1.0,
      isUserVerified: true,
    );
  }

  static String _text(DemoReport r) => [
    r.lab,
    r.title,
    for (final d in r.results) '${d.name} ${d.value} ${d.unit} ${d.range}',
    r.note,
    ...r.medications,
  ].join('\n');

  /// A one-page PDF of the report, so the document viewer has a source.
  static Future<List<int>> _pdf(DemoReport r, DateTime at) {
    final doc = pw.Document();
    doc.addPage(pw.Page(
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(r.lab, style: const pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.Text('FICTIONAL DEMO REPORT · ${at.day}/${at.month}/${at.year}'),
          pw.SizedBox(height: 20),
          for (final d in r.results)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Text('${d.name}   ${d.value} ${d.unit}   (${d.range})'),
            ),
          pw.SizedBox(height: 16),
          pw.Text(r.note),
          for (final m in r.medications) pw.Text('Rx: $m'),
        ],
      ),
    ));
    return doc.save();
  }
}
