import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/core/database/models/clinical_event_entry.dart';
import 'package:swaiva_app/core/database/models/cloud_consent_entry.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/medication_entry.dart';
import 'package:swaiva_app/core/database/models/observation_entry.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/appointment_prep/domain/visit_brief_service.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/qa/domain/qa_tool_dispatcher.dart';

/// Privacy invariant 5: one profile's data never appears in the other's
/// answers, search results or visit brief. Fictional data only.
void main() {
  late AppDatabase db;
  const self = ProfileIds.self;
  const parent = ProfileIds.parent;
  final now = DateTime.now().millisecondsSinceEpoch;

  DocumentEntry doc(String id, String title) => DocumentEntry(
    id: id,
    title: title,
    docType: DocType.labReport,
    encryptedFilePath: 'vault/$id.enc',
    mimeType: 'application/pdf',
    providerName: '$title Labs',
    reportDate: now - 86400000,
    importedAt: now,
    processingStatus: ProcessingStatus.verified,
  );

  ObservationEntry glucose(String id, String docId, double v) =>
      ObservationEntry(
        id: id,
        docId: docId,
        canonicalCode: 'GLUCOSE_FASTING',
        rawTestName: 'Fasting Glucose',
        valueNumeric: v,
        valueText: '$v',
        unit: 'mg/dL',
        refRangeLow: 70,
        refRangeHigh: 100,
        refRangeRaw: '70-100',
        abnormalFlag: v > 100 ? AbnormalFlag.high : AbnormalFlag.normal,
        observedAt: now - 86400000,
        pageNum: 1,
        bboxJson: '[0,0,1,1]',
        confidence: 0.95,
      );

  setUp(() {
    db = AppDatabase.openInMemory();
    db.insertParentProfile('Amma');

    db.insertDocument(doc('self-doc', 'SelfPanel'), profileId: self);
    db.insertObservations([glucose('self-obs', 'self-doc', 88)],
        profileId: self);
    db.insertOcrFts(
        docId: 'self-doc',
        pageNum: 1,
        rawText: 'SELFONLY fasting glucose 88',
        profileId: self);

    db.insertDocument(doc('par-doc', 'ParentPanel'), profileId: parent);
    db.insertObservations([glucose('par-obs', 'par-doc', 110)],
        profileId: parent);
    db.insertMedications([
      MedicationEntry(
        id: 'par-med',
        docId: 'par-doc',
        drugNameRaw: 'Metformin',
        genericName: 'Metformin',
        dosage: '500mg',
        prescribedAt: now - 86400000,
        pageNum: 1,
        bboxJson: '[0,0,1,1]',
        confidence: 0.9,
      ),
    ], profileId: parent);
    db.insertClinicalEvents([
      ClinicalEventEntry(
        id: 'par-evt',
        docId: 'par-doc',
        eventType: ClinicalEventType.finding,
        summaryText: 'PARENTONLY prediabetes',
        eventDate: now - 86400000,
        pageNum: 1,
        bboxJson: '[0,0,1,1]',
        confidence: 0.9,
      ),
    ], profileId: parent);
    db.insertOcrFts(
        docId: 'par-doc',
        pageNum: 1,
        rawText: 'PARENTONLY fasting glucose 110',
        profileId: parent);
    db.insertChatMessage(
      ChatMessageEntry(
        id: 'par-chat',
        sessionId: 'default_session',
        role: 'user',
        content: 'PARENTONLY question',
        createdAt: now,
      ),
      profileId: parent,
    );
    db.insertConsentLog(
      CloudConsentEntry(
        id: 'par-log',
        timestamp: now,
        destinationProvider: 'google',
        queryIntent: 'explain',
        disclosedFieldsJson: '[]',
        payloadSha256: 'x',
        userDecision: UserDecision.approvedOnce,
      ),
      profileId: parent,
    );
  });

  tearDown(() => db.dispose());

  test('document reads are scoped', () {
    expect(db.getAllDocuments(profileId: self).map((d) => d.id), ['self-doc']);
    expect(db.getAllDocuments(profileId: parent).map((d) => d.id), ['par-doc']);
    expect(db.getAllDocuments(profileId: self, abnormalOnly: true), isEmpty);
    expect(db.getDocumentById('par-doc', profileId: self), isNull);
    expect(db.searchDocuments('Panel', profileId: self).map((d) => d.id),
        ['self-doc']);
    expect(db.searchDocuments('Metformin', profileId: self), isEmpty);
  });

  test('observation reads are scoped', () {
    expect(
      db
          .getObservationsByCanonicalCode('GLUCOSE_FASTING', profileId: self)
          .map((o) => o.valueNumeric),
      [88],
    );
    expect(db.getObservationsForDocument('par-doc', profileId: self), isEmpty);
    expect(db.getObservationById('par-obs', profileId: self), isNull);
    expect(db.getAbnormalObservations(profileId: self), isEmpty);
    expect(db.getAbnormalObservations(profileId: parent), hasLength(1));
    expect(db.getDistinctBiomarkersWithCount(profileId: self, minCount: 1)
        .map((o) => o.valueNumeric), [88]);
  });

  test('medications, events, chat and audit logs are scoped', () {
    expect(db.getAllMedications(profileId: self), isEmpty);
    expect(db.getMedicationsForDocument('par-doc', profileId: self), isEmpty);
    expect(db.getClinicalEventsForDocument('par-doc', profileId: self), isEmpty);
    expect(db.getChatMessages(profileId: self), isEmpty);
    expect(db.getChatMessages(profileId: parent), hasLength(1));
    expect(db.getAllConsentLogs(profileId: self), isEmpty);
  });

  test('full-text search is scoped', () {
    expect(db.searchOcrFts('glucose', profileId: self).single['doc_id'],
        'self-doc');
    expect(db.searchOcrFts('PARENTONLY', profileId: self), isEmpty);
  });

  test('cross-profile writes are rejected or no-ops', () {
    expect(
      () => db.insertObservations([glucose('x', 'par-doc', 1)],
          profileId: self),
      throwsA(isA<ProfileMismatchException>()),
    );
    expect(
      () => db.insertOcrFts(
          docId: 'par-doc', pageNum: 1, rawText: 'x', profileId: self),
      throwsA(isA<ProfileMismatchException>()),
    );
    db.updateObservation(glucose('par-obs', 'par-doc', 999), profileId: self);
    expect(db.getObservationById('par-obs', profileId: parent)!.valueNumeric,
        110);
    db.deleteDocument('par-doc', profileId: self);
    expect(db.getDocumentById('par-doc', profileId: parent), isNotNull);
    db.clearChatMessages(profileId: self);
    expect(db.getChatMessages(profileId: parent), hasLength(1));
  });

  test("the parent's 110 never appears in the user's answers or tools",
      () async {
    final dict = BiomarkerDictionary(const []);
    final tools = QaToolDispatcher(db: db, dictionary: dict, profileId: self);
    for (final q in [
      'what is my fasting glucose',
      'show out of range tests',
      'latest report',
    ]) {
      final r = tools.tryDispatch(q);
      if (r == null) continue;
      expect(r.factualSummary, isNot(contains('110')), reason: q);
      expect(r.observations.map((o) => o.id), isNot(contains('par-obs')));
    }

    final qa = GroundedQaService(db: db, dictionary: dict, profileId: self);
    for (final q in ['fasting glucose', 'PARENTONLY', 'Metformin']) {
      final a = await qa.answerQuestion(q);
      expect(a.sourceFacts.map((f) => f.observationId),
          isNot(contains('par-obs')), reason: q);
      // The query itself may be echoed back; the parent's record content
      // (value 110, dosage 500mg, event text) must not appear.
      for (final leaked in ['110', '500mg', 'prediabetes']) {
        expect(a.educationalExplanation, isNot(contains(leaked)), reason: q);
      }
    }
  });

  test("the user's visit brief has none of the parent's data", () {
    final brief = VisitBriefService(db: db, profileId: self)
        .buildBrief(timeframe: BriefTimeframe.last6Months);
    expect(brief.medications, isEmpty);
    expect(brief.clinicalEvents, isEmpty);
    expect(brief.abnormalObservations, isEmpty);

    final parentBrief = VisitBriefService(db: db, profileId: parent)
        .buildBrief(timeframe: BriefTimeframe.last6Months);
    expect(parentBrief.medications, hasLength(1));
  });
}
