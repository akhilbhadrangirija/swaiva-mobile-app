// ignore_for_file: avoid_print
//
// Swaiva prototype micro-benchmarks (host-side, synthetic data only).
// Run:  flutter test benchmarks/perf_microbench_test.dart
//
// Measures only pure-Dart code paths that execute on the Dart VM under
// `flutter test`. ML Kit OCR, Printing.raster (PDF rendering), Gemini Nano
// (AICore) and secure storage are platform plugins and are NOT exercised here.
// No network calls are made. Results are host (desktop VM, JIT) timings and
// are not representative of Android device performance.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/ai/local_llm_service.dart';
import 'package:swaiva_app/core/ai/safety_guardrail.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/core/security/encrypted_vault.dart';
import 'package:swaiva_app/core/security/keystore_provider.dart';
import 'package:swaiva_app/core/security/pii_scrubber.dart';
import 'package:swaiva_app/features/appointment_prep/domain/visit_brief_service.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/trends/domain/trend_calculator.dart';

final _results = <Map<String, dynamic>>[];

Future<void> bench(
  String name,
  Future<void> Function() fn, {
  int warmup = 3,
  int runs = 30,
  String? note,
}) async {
  for (var i = 0; i < warmup; i++) {
    await fn();
  }
  final samples = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    await fn();
    sw.stop();
    samples.add(sw.elapsedMicroseconds / 1000.0);
  }
  samples.sort();
  double pct(double p) =>
      samples[min(samples.length - 1, (p * (samples.length - 1)).round())];
  final r = {
    'name': name,
    'n': runs,
    'median_ms': double.parse(pct(0.5).toStringAsFixed(3)),
    'p90_ms': double.parse(pct(0.9).toStringAsFixed(3)),
    'min_ms': double.parse(samples.first.toStringAsFixed(3)),
    'max_ms': double.parse(samples.last.toStringAsFixed(3)),
    ...note != null ? {'note': note} : <String, dynamic>{},
  };
  _results.add(r);
  print('BENCH ${jsonEncode(r)}');
}

const _syntheticReport = '''
SYNTHETIC DIAGNOSTICS LAB
Patient Name: Test Person
UHID: SYN-000123
Phone: 9876543210
Report Date: 12/03/2026
Glucose Fasting 104 mg/dL 70 - 100
HbA1c 6.1 % 4.0 - 5.6
Total Cholesterol 212 mg/dL 0 - 200
HDL Cholesterol 42 mg/dL 40 - 60
LDL Cholesterol 138 mg/dL 0 - 100
Triglycerides 168 mg/dL 0 - 150
Hemoglobin 13.8 g/dL 13.0 - 17.0
TSH 2.4 uIU/mL 0.4 - 4.0
Creatinine 0.9 mg/dL 0.7 - 1.3
Vitamin D 18 ng/mL 30 - 100
''';

List<ObservationEntry> _syntheticObservations(int docs, String docPrefix) {
  const codes = ['GLUCOSE_FASTING', 'HBA1C', 'LDL', 'HDL', 'TRIGLYCERIDES',
    'TOTAL_CHOLESTEROL', 'HEMOGLOBIN', 'TSH', 'CREATININE', 'VITAMIN_D'];
  final rnd = Random(42);
  final out = <ObservationEntry>[];
  final base = DateTime(2024, 1, 1).millisecondsSinceEpoch;
  for (var d = 0; d < docs; d++) {
    for (var c = 0; c < codes.length; c++) {
      out.add(ObservationEntry(
        id: '$docPrefix-$d-$c',
        docId: '$docPrefix-$d',
        canonicalCode: codes[c],
        rawTestName: codes[c],
        valueNumeric: 50 + rnd.nextDouble() * 100,
        valueText: '0',
        abnormalFlag: AbnormalFlag.normal,
        observedAt: base + d * 30 * 86400000,
        pageNum: 1,
        bboxJson: '[0,0,1,1]',
        confidence: 0.95,
      ));
    }
  }
  return out;
}

DocumentEntry _doc(String id, int date) => DocumentEntry(
      id: id,
      title: 'Synthetic $id',
      docType: DocType.labReport,
      encryptedFilePath: 'docs/$id.enc',
      mimeType: 'application/pdf',
      reportDate: date,
      importedAt: date,
      processingStatus: ProcessingStatus.verified,
    );

void main() {
  late BiomarkerDictionary dict;
  late Directory vaultDir;

  setUpAll(() async {
    dict = BiomarkerDictionary.fromJsonString(
        File('assets/data/biomarker_dictionary.json').readAsStringSync());
    vaultDir = await Directory.systemTemp.createTemp('swaiva_bench_vault_');
  });

  tearDownAll(() async {
    if (await vaultDir.exists()) await vaultDir.delete(recursive: true);
    final out = File('benchmarks/raw_host_results.json');
    out.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
      'environment': {
        'os': Platform.operatingSystem,
        'os_version': Platform.operatingSystemVersion,
        'cpus': Platform.numberOfProcessors,
        'dart': Platform.version,
        'mode': 'flutter test (Dart VM, JIT, debug asserts on)',
      },
      'results': _results,
    }));
  });

  test('AES-256-GCM vault encrypt/decrypt (pure-Dart cryptography)', () async {
    final vault = EncryptedVault(
        keystoreProvider: KeystoreProvider(), customVaultDir: vaultDir.path);
    final rnd = Random(1);
    for (final kb in [100, 1024, 5120]) {
      final bytes = List<int>.generate(kb * 1024, (_) => rnd.nextInt(256));
      final runs = kb >= 5120 ? 5 : 15;
      await bench('vault_encrypt_write_${kb}KB',
          () => vault.encryptAndSaveBytes(plainBytes: bytes, relativePath: 'b/$kb.enc'),
          warmup: 1, runs: runs);
      await bench('vault_read_decrypt_${kb}KB',
          () => vault.readAndDecrypt(relativePath: 'b/$kb.enc'),
          warmup: 1, runs: runs);
    }
  });

  test('SQLite insert/query latency (in-memory, plain sqlite3)', () async {
    var round = 0;
    await bench('db_insert_100_observations_txn', () async {
      final db = AppDatabase.openInMemory();
      final prefix = 'r${round++}';
      for (var d = 0; d < 10; d++) {
        db.insertDocument(_doc('$prefix-$d', 0), profileId: 1);
      }
      db.insertObservations(_syntheticObservations(10, prefix), profileId: 1);
      db.dispose();
    }, note: 'includes schema init + 10 doc inserts + 100-row transactional insert');

    final db = AppDatabase.openInMemory();
    final base = DateTime(2024, 1, 1).millisecondsSinceEpoch;
    for (var d = 0; d < 200; d++) {
      db.insertDocument(_doc('doc-$d', base + d * 86400000), profileId: 1);
    }
    db.insertObservations(_syntheticObservations(200, 'doc'), profileId: 1);
    for (var d = 0; d < 200; d++) {
      db.insertOcrFts(docId: 'doc-$d', pageNum: 1, rawText: _syntheticReport, profileId: 1);
    }
    await bench('timeline_getAllDocuments_200docs_sorted', () async {
      db.getAllDocuments(profileId: 1);
    });
    await bench('db_getObservationsByCanonicalCode_200pts', () async {
      db.getObservationsByCanonicalCode('HBA1C', profileId: 1);
    });
    await bench('db_fts5_search_200docs', () async {
      db.searchOcrFts('cholesterol', profileId: 1);
    });
    db.dispose();
  });

  test('Trend calculation', () async {
    for (final n in [10, 100, 1000]) {
      final obs = _syntheticObservations(n, 't');
      await bench('trend_computeTrends_${n * 10}obs',
          () async => TrendCalculator.computeTrends(obs, minCount: 2));
    }
  });

  test('PII scrubbing and safety filter', () async {
    final big = List.filled(20, _syntheticReport).join('\n');
    await bench('pii_scrubRawText_1report', () async => PiiScrubber.scrubRawText(_syntheticReport), runs: 200);
    await bench('pii_scrubRawText_20reports_${big.length}chars', () async => PiiScrubber.scrubRawText(big), runs: 50);
    await bench('safety_evaluate_query', () async => SafetyGuardrail.evaluate(
        text: 'How has my HbA1c changed over the last year?', isUserQuery: true), runs: 200);
  });

  test('Text-path extraction (rule-based parser, no OCR)', () async {
    final extractor = LocalDocumentExtractor(dictionary: dict);
    var i = 0;
    final db = AppDatabase.openInMemory();
    await bench('extract_from_text_1page', () async {
      final id = 'x${i++}';
      db.insertDocument(_doc(id, DateTime(2026, 3, 12).millisecondsSinceEpoch), profileId: 1);
      await extractor.extractAndSaveFromText(docId: id, rawText: _syntheticReport, db: db, profileId: 1);
    }, note: 'parse + normalise + DB persist of a 10-biomarker synthetic page');
    print('extracted observations on last run: ${db.getObservationsForDocument('x${i - 1}', profileId: 1).length}');
    db.dispose();
  });

  test('Grounded Q&A (deterministic engine) and visit brief PDF', () async {
    final db = AppDatabase.openInMemory();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var d = 0; d < 12; d++) {
      db.insertDocument(_doc('q-$d', now - (12 - d) * 14 * 86400000), profileId: 1);
    }
    final obs = _syntheticObservations(12, 'q')
        .map((o) => ObservationEntry(
              id: o.id, docId: o.docId, canonicalCode: o.canonicalCode,
              rawTestName: o.rawTestName, valueNumeric: o.valueNumeric,
              valueText: o.valueText, abnormalFlag: o.abnormalFlag,
              observedAt: now - (12 - int.parse(o.docId.split('-')[1])) * 14 * 86400000,
              pageNum: 1, bboxJson: o.bboxJson, confidence: o.confidence))
        .toList();
    db.insertObservations(obs, profileId: 1);
    final qa = GroundedQaService(
      db: db,
      dictionary: dict,
      localLlmService: LocalLlmService(forcedEngine: AiInferenceEngine.deterministicEngine),
      profileId: 1,
    );
    final sample = await qa.answerQuestion('How has my HbA1c changed?');
    print('qa sample: facts=${sample.sourceFacts.length} deflected=${sample.isDeflected}');
    await bench('qa_answer_deterministic_trend_question',
        () => qa.answerQuestion('How has my HbA1c changed?'));
    await bench('qa_answer_safety_deflection',
        () => qa.answerQuestion('Do I have diabetes?'));

    final svc = VisitBriefService(db: db, profileId: 1);
    late VisitBriefData brief;
    await bench('visit_brief_build', () async {
      brief = svc.buildBrief();
    });
    var size = 0;
    await bench('visit_brief_pdf_generate', () async {
      size = (await svc.generatePdfBytes(brief)).length;
    }, runs: 15);
    print('visit brief PDF size: $size bytes');
    db.dispose();
  });
}
