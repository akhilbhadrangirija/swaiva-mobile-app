import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/core/database/models/clinical_event_entry.dart';
import 'package:swaiva_app/core/database/models/cloud_consent_entry.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/medication_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/security/biometric_service.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.openInMemory();
  });

  tearDown(() {
    db.dispose();
  });

  test('Document CRUD and sorting by date', () {
    final doc1 = DocumentEntry(
      id: 'doc-1',
      title: 'Dr Lal PathLabs Blood Test',
      docType: DocType.labReport,
      encryptedFilePath: 'vault/doc1.enc',
      mimeType: 'application/pdf',
      pageCount: 2,
      providerName: 'Dr. Lal PathLabs',
      reportDate: 1770000000000,
      importedAt: 1770001000000,
      processingStatus: ProcessingStatus.verified,
    );

    final doc2 = DocumentEntry(
      id: 'doc-2',
      title: 'Thyrocare Profile',
      docType: DocType.labReport,
      encryptedFilePath: 'vault/doc2.enc',
      mimeType: 'application/pdf',
      pageCount: 1,
      providerName: 'Thyrocare',
      reportDate: 1775000000000, // Newer report date
      importedAt: 1770000000000,
      processingStatus: ProcessingStatus.verified,
    );

    db.insertDocument(doc1, profileId: 1);
    db.insertDocument(doc2, profileId: 1);

    final allDocs = db.getAllDocuments(profileId: 1);
    expect(allDocs.length, 2);
    // doc2 should be first because its reportDate is newer
    expect(allDocs.first.id, 'doc-2');
    expect(allDocs.last.id, 'doc-1');

    final fetched = db.getDocumentById('doc-1', profileId: 1);
    expect(fetched?.providerName, 'Dr. Lal PathLabs');
  });

  test('Observations insertion and cascade delete on document deletion', () {
    final doc = DocumentEntry(
      id: 'doc-test-cascade',
      title: 'Apollo Clinic Report',
      docType: DocType.labReport,
      encryptedFilePath: 'vault/apollo.enc',
      mimeType: 'application/pdf',
      importedAt: 1770000000000,
      processingStatus: ProcessingStatus.verified,
    );
    db.insertDocument(doc, profileId: 1);

    final obs1 = ObservationEntry(
      id: 'obs-1',
      docId: 'doc-test-cascade',
      canonicalCode: 'HBA1C',
      rawTestName: 'Glycosylated Hemoglobin',
      valueNumeric: 6.8,
      valueText: '6.8',
      unit: '%',
      refRangeLow: 4.0,
      refRangeHigh: 5.6,
      refRangeRaw: '4.0 - 5.6',
      abnormalFlag: AbnormalFlag.high,
      observedAt: 1770000000000,
      pageNum: 1,
      bboxJson: '[0.1, 0.2, 0.4, 0.25]',
      confidence: 0.95,
    );

    final obs2 = ObservationEntry(
      id: 'obs-2',
      docId: 'doc-test-cascade',
      canonicalCode: 'CHOL_LDL',
      rawTestName: 'LDL Cholesterol',
      valueNumeric: 130.0,
      valueText: '130',
      unit: 'mg/dL',
      refRangeLow: 50.0,
      refRangeHigh: 100.0,
      refRangeRaw: '50 - 100',
      abnormalFlag: AbnormalFlag.high,
      observedAt: 1770000000000,
      pageNum: 1,
      bboxJson: '[0.1, 0.3, 0.4, 0.35]',
      confidence: 0.92,
    );

    final med = MedicationEntry(
      id: 'med-1',
      docId: 'doc-test-cascade',
      drugNameRaw: 'Metformin 500mg',
      genericName: 'Metformin',
      dosage: '500 mg',
      frequency: '1-0-1',
      prescribedAt: 1770000000000,
      pageNum: 1,
      bboxJson: '[0.1, 0.5, 0.5, 0.55]',
      confidence: 0.90,
    );

    final event = ClinicalEventEntry(
      id: 'event-1',
      docId: 'doc-test-cascade',
      eventType: ClinicalEventType.impression,
      summaryText: 'Grade 1 Fatty Liver changes observed',
      eventDate: 1770000000000,
      pageNum: 1,
      bboxJson: '[0.1, 0.7, 0.8, 0.75]',
      confidence: 0.88,
    );

    db.insertObservations([obs1, obs2], profileId: 1);
    db.insertMedications([med], profileId: 1);
    db.insertClinicalEvents([event], profileId: 1);

    // Verify entities exist
    expect(db.getObservationsForDocument('doc-test-cascade', profileId: 1).length, 2);
    expect(db.getMedicationsForDocument('doc-test-cascade', profileId: 1).length, 1);
    expect(db.getClinicalEventsForDocument('doc-test-cascade', profileId: 1).length, 1);

    // Delete Document -> MUST Cascade Delete all dependent records (PRD Invariant 3)
    db.deleteDocument('doc-test-cascade', profileId: 1);

    expect(db.getDocumentById('doc-test-cascade', profileId: 1), isNull);
    expect(db.getObservationsForDocument('doc-test-cascade', profileId: 1).isEmpty, isTrue);
    expect(db.getMedicationsForDocument('doc-test-cascade', profileId: 1).isEmpty, isTrue);
    expect(db.getClinicalEventsForDocument('doc-test-cascade', profileId: 1).isEmpty, isTrue);
  });

  test('Cloud consent logs immutable storage and wipe', () {
    final consent = CloudConsentEntry(
      id: 'consent-1',
      timestamp: 1770000000000,
      destinationProvider: 'Google Cloud Run -> Gemini Flash',
      queryIntent: 'VISIT_BRIEF_GENERATION',
      disclosedFieldsJson:
          '{"observations": [{"code": "HBA1C", "value": 6.8}]}',
      payloadSha256: 'abc123hash',
      userDecision: UserDecision.approvedOnce,
    );

    db.insertConsentLog(consent, profileId: 1);
    final logs = db.getAllConsentLogs(profileId: 1);
    expect(logs.length, 1);
    expect(logs.first.destinationProvider, 'Google Cloud Run -> Gemini Flash');
    expect(logs.first.userDecision, UserDecision.approvedOnce);

    db.wipeAllData();
    expect(db.getAllConsentLogs(profileId: 1).isEmpty, isTrue);
  });

  test('ChatMessageEntry persistence, retrieval by session, and wipe', () {
    final msg1 = ChatMessageEntry(
      id: 'msg-1',
      sessionId: 'session-a',
      role: 'user',
      content: 'How has my fasting glucose changed?',
      createdAt: 1770000000000,
    );

    final msg2 = ChatMessageEntry(
      id: 'msg-2',
      sessionId: 'session-a',
      role: 'assistant',
      content: 'Your fasting glucose has decreased by 12.0 mg/dL.',
      engine: AiInferenceEngine.builtInGeminiNano,
      trend: ChatTrendSummary(
        canonicalCode: 'GLUCOSE_FASTING',
        testName: 'Fasting Blood Sugar',
        unit: 'mg/dL',
        deltaFromPrevious: -12.0,
        percentChangeFromPrevious: -11.4,
      ),
      createdAt: 1770000001000,
      latencyMs: 145,
    );

    db.insertChatMessage(msg1, profileId: 1);
    db.insertChatMessage(msg2, profileId: 1);

    final sessionMessages = db.getChatMessages(sessionId: 'session-a', profileId: 1);
    expect(sessionMessages.length, 2);
    expect(sessionMessages.first.id, 'msg-1');
    expect(sessionMessages.first.isUser, isTrue);
    expect(sessionMessages.last.id, 'msg-2');
    expect(sessionMessages.last.isAssistant, isTrue);
    expect(sessionMessages.last.engine, AiInferenceEngine.builtInGeminiNano);
    expect(sessionMessages.last.trend?.deltaFromPrevious, -12.0);

    db.wipeAllData();
    expect(db.getChatMessages(sessionId: 'session-a', profileId: 1).isEmpty, isTrue);
  });

  test('BiometricService session guard lock timeout', () {
    final bio = BiometricService();
    expect(bio.isLocked, isTrue);

    bio.unlockForTesting();
    expect(bio.isLocked, isFalse);

    // Simulate pause and immediate resume (<60s)
    bio.onAppPaused();
    expect(bio.onAppResumed(), isFalse);
    expect(bio.isLocked, isFalse);

    // Manual lock
    bio.lock();
    expect(bio.isLocked, isTrue);
  });
}
