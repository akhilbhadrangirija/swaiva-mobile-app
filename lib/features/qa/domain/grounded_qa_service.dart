import '../../../app/config/app_constants.dart';
import '../../../core/ai/ai_engine_types.dart';
import '../../../core/ai/local_llm_service.dart';
import '../../../core/ai/safety_guardrail.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/models/chat_message_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../trends/domain/trend_calculator.dart';
import 'qa_tool_dispatcher.dart';
import '../../../core/ai/grounding/fact.dart';
import '../../../core/ai/grounding/fact_builder.dart';
import '../../../core/ai/grounding/fact_prompt_builder.dart';
import '../../../core/ai/grounding/citation_swapper.dart';
import '../../../core/ai/grounding/general_answerer.dart';
import '../../../core/ai/grounding/grounded_answerer.dart';
import '../../../core/database/models/consent_record.dart';
import 'ask_router.dart';
import '../../../core/normalizer/legacy_codes.dart';

class CitedFact {
  final String statement;
  final String observationId;
  final String documentId;
  final int pageNum;
  final List<double> boundingBox;

  CitedFact({
    required this.statement,
    required this.observationId,
    required this.documentId,
    required this.pageNum,
    required this.boundingBox,
  });

  Map<String, dynamic> toMap() {
    return {
      'statement': statement,
      'observation_id': observationId,
      'document_id': documentId,
      'page_num': pageNum,
    };
  }
}

class GroundedQaResponse {
  final List<CitedFact> sourceFacts;
  final BiomarkerTrendSummary? calculatedTrend;
  final String educationalExplanation;
  final String? uncertaintyNote;
  final String safetyDisclaimer;
  final bool isDeflected;
  final AiInferenceEngine engineUsed;

  GroundedQaResponse({
    required this.sourceFacts,
    this.calculatedTrend,
    required this.educationalExplanation,
    this.uncertaintyNote,
    this.safetyDisclaimer = AppConstants.groundedQaDisclaimer,
    this.isDeflected = false,
    this.engineUsed = AiInferenceEngine.deterministicEngine,
  });

  List<String> get deterministicCalculations {
    if (calculatedTrend == null) return [];
    final t = calculatedTrend!;
    final lines = <String>[];
    if (t.deltaFromPrevious != null) {
      final sign = t.deltaFromPrevious! >= 0 ? '+' : '';
      lines.add(
        '${t.canonicalCode}: $sign${t.deltaFromPrevious!.toStringAsFixed(1)} ${t.unit ?? ""} (${t.percentChangeFromPrevious?.toStringAsFixed(1) ?? "0"}%) from previous reading',
      );
    }
    return lines;
  }
}

/// Live streaming event emitted during real-time chat answer generation
class GroundedQaStreamEvent {
  final List<CitedFact> sourceFacts;
  final BiomarkerTrendSummary? calculatedTrend;
  final String textChunk;
  final String accumulatedText;
  final bool isDone;
  final bool isDeflected;
  final AiInferenceEngine engineUsed;

  const GroundedQaStreamEvent({
    required this.sourceFacts,
    this.calculatedTrend,
    required this.textChunk,
    required this.accumulatedText,
    required this.isDone,
    this.isDeflected = false,
    this.engineUsed = AiInferenceEngine.deterministicEngine,
  });
}

/// Service executing grounded cited Q&A over local health records.
/// Combines hybrid retrieval (FTS5 + relational), deterministic verification,
/// and local LLM educational synthesis using LocalLlmService.
class GroundedQaService {
  final AppDatabase db;
  final BiomarkerDictionary dictionary;
  final LocalLlmService localLlmService;

  /// Answers, citations and searches use only this profile's records.
  final int profileId;

  /// Shared write-and-check pipeline (fact ids, number check, citation
  /// swap, template fallback) for both writers. When null, the prototype's
  /// LocalLlmService path is used (kept for existing tests).
  final GroundedAnswerer? answerer;

  /// Answers questions that match none of the records, labelled as general
  /// information (D-031). When null, the fixed "no results" text is shown.
  final GeneralAnswerer? general;

  GroundedQaService({
    required this.db,
    required this.dictionary,
    required this.profileId,
    this.answerer,
    this.general,
    LocalLlmService? localLlmService,
  }) : localLlmService = localLlmService ?? LocalLlmService();

  /// Code-written line above a general answer to a test with no results.
  static const noResultsForTest = 'None of your reports have results for this test.';

  /// Open question: search this profile's scrubbed report text (FTS5),
  /// then answer from the test results of the matching reports.
  Future<GroundedQaResponse> _answerOpenQuestion(String query) async {
    final hits = db.searchReportText(query, profileId: profileId, limit: 3);
    final observations = <ObservationEntry>[
      for (final h in hits)
        ...db.getObservationsForDocument(h.reportId, profileId: profileId),
    ];
    if (observations.isEmpty) {
      final none = _noResults(hits);
      if (hits.isNotEmpty || general == null) return none;
      return _generalResponse(query, fallback: none.educationalExplanation);
    }
    final citations =
        observations.map(_citedFact).whereType<CitedFact>().toList();
    final g = await _groundedAnswer(query, observations, citations);
    return GroundedQaResponse(
      sourceFacts: citations,
      educationalExplanation: g.text,
      engineUsed: g.engine,
    );
  }

  /// [_answerOpenQuestion] while the writer works: citations first, then
  /// each checked sentence as soon as it passes.
  Stream<GroundedQaStreamEvent> _streamOpenQuestion(
    String query,
    AiInferenceEngine engine,
  ) async* {
    final hits = db.searchReportText(query, profileId: profileId, limit: 3);
    final observations = <ObservationEntry>[
      for (final h in hits)
        ...db.getObservationsForDocument(h.reportId, profileId: profileId),
    ];
    if (observations.isEmpty) {
      final none = _noResults(hits);
      if (hits.isNotEmpty || general == null) {
        yield _doneEvent(none);
      } else {
        yield* _streamGeneral(query, fallback: none.educationalExplanation);
      }
      return;
    }
    final citations =
        observations.map(_citedFact).whereType<CitedFact>().toList();
    yield GroundedQaStreamEvent(
      sourceFacts: citations,
      textChunk: '',
      accumulatedText: '',
      isDone: false,
      engineUsed: engine,
    );
    yield* _streamGrounded(query, observations, citations: citations);
  }

  GroundedQaResponse _noResults(List<({String reportId, String body})> hits) {
    final titles = hits
        .map((h) => db.getDocumentById(h.reportId, profileId: profileId)?.title)
        .whereType<String>()
        .toList();
    return GroundedQaResponse(
      sourceFacts: const [],
      educationalExplanation: titles.isEmpty
          ? "None of this profile's reports mention that."
          : 'These reports mention it: ${titles.join(', ')}. They have no '
                'test results to explain.',
      engineUsed: AiInferenceEngine.deterministicEngine,
    );
  }

  /// Facts -> streamed writer -> each sentence checked -> shown; or the
  /// template answer.
  Stream<GroundedQaStreamEvent> _streamGrounded(
    String query,
    List<ObservationEntry> observations, {
    required List<CitedFact> citations,
    BiomarkerTrendSummary? trend,
  }) async* {
    final facts = FactBuilder.fromObservations(db, profileId, observations);
    await for (final u in answerer!.answerStream(
      WriterRequest(
        purpose: ConsentPurpose.explain,
        profileId: profileId,
        task: WriterTask.answer,
        question: query,
        facts: facts,
      ),
      marker: _sourceMarker(citations),
    )) {
      yield GroundedQaStreamEvent(
        sourceFacts: citations,
        calculatedTrend: trend,
        textChunk: '',
        accumulatedText: u.text,
        isDone: u.isDone,
        engineUsed: u.engine,
      );
    }
  }

  /// A general answer (no records sent), streamed sentence by sentence.
  Stream<GroundedQaStreamEvent> _streamGeneral(
    String query, {
    required String fallback,
    String? preface,
    List<CitedFact> sourceFacts = const [],
  }) async* {
    await for (final u in general!.answerStream(
      profileId: profileId,
      question: query,
      fallback: fallback,
      preface: preface,
    )) {
      yield GroundedQaStreamEvent(
        sourceFacts: sourceFacts,
        textChunk: '',
        accumulatedText: u.text,
        isDone: u.isDone,
        engineUsed: u.engine,
      );
    }
  }

  Future<GroundedQaResponse> _generalResponse(
    String query, {
    required String fallback,
    String? preface,
    List<CitedFact> sourceFacts = const [],
  }) async {
    final last = await _streamGeneral(
      query,
      fallback: fallback,
      preface: preface,
      sourceFacts: sourceFacts,
    ).last;
    return GroundedQaResponse(
      sourceFacts: sourceFacts,
      educationalExplanation: last.accumulatedText,
      engineUsed: last.engineUsed,
    );
  }

  /// A value question about a test with no results: general information
  /// about the test, under a line saying there are no results.
  /// The question sent for a test with no results: about the test itself,
  /// written by code ("What was my last X?" cannot be answered generally).
  String _aboutTest(QaToolResult r) {
    final code = '${r.arguments['test']}';
    final name = (dictionary.getDefinition(code) ??
                dictionary.getDefinition(LegacyCodes.normalise(code)))
            ?.name ??
        'this';
    return 'What is the $name test, and what does it show?';
  }

  /// For "How can I lower my cholesterol?": a code-written line with the
  /// latest stored value of that test, above the general answer. Null when
  /// the question is not advice, names no test, or the test has no results.
  ({String line, List<CitedFact> citations})? _latestReading(String query) {
    if (!AskRouter.isAdviceQuestion(query)) return null;
    final r = QaToolDispatcher(
      db: db,
      dictionary: dictionary,
      profileId: profileId,
    ).tryDispatch(query);
    if (r == null ||
        r.toolName != 'get_test_history' ||
        r.observations.isEmpty) {
      return null;
    }
    final latest = r.observations.reduce(
      (a, b) => b.observedAt > a.observedAt ? b : a,
    );
    final f = FactBuilder.fromObservations(db, profileId, [latest]).single;
    final unit = f.unit == null || f.unit!.isEmpty ? '' : ' ${f.unit}';
    final range = f.rangeText == null || f.rangeText!.isEmpty
        ? ''
        : ', printed range ${f.rangeText}';
    final cited = _citedFact(latest);
    return (
      line: cited == null
          ? 'Your latest ${f.testName} was ${f.valueText}$unit$range '
                '(${CitationSwapper.label(f)}).'
          : 'Your latest ${f.testName} was ${f.valueText}$unit$range [1].',
      citations: [?cited],
    );
  }

  bool _isGeneral(String query) =>
      answerer != null &&
      general != null &&
      AskRouter.isGeneralQuestion(query);

  /// Shown when a general question could not get an AI answer: the
  /// dictionary's description of a named test, else a pointer to what Ask
  /// can answer from the records.
  String _generalFallback(String query) {
    final code = dictionary.matchCanonicalCode(query);
    final def = code == null ? null : dictionary.getDefinition(code);
    if (def != null && def.description.isNotEmpty) {
      return '**${def.name}**\n\n${def.description}';
    }
    return "I couldn't write a general answer right now. You can ask about "
        'your own reports, for example "What was my last HbA1c?"';
  }

  bool _generalForEmptyTool(QaToolResult r) =>
      general != null &&
      r.observations.isEmpty &&
      r.toolName == 'get_test_history';

  CitedFact? _citedFact(ObservationEntry o) {
    final doc = db.getDocumentById(o.docId, profileId: profileId);
    if (doc == null) return null;
    final date = DateTime.fromMillisecondsSinceEpoch(o.observedAt)
        .toString()
        .split(' ')[0];
    final unit = o.unit == null ? '' : ' ${o.unit}';
    return CitedFact(
      statement: '${o.rawTestName}: ${o.valueText}$unit (${doc.title}, $date)',
      observationId: o.id,
      documentId: o.docId,
      pageNum: o.pageNum,
      boundingBox: o.boundingBox,
    );
  }

  GroundedQaStreamEvent _doneEvent(GroundedQaResponse r) => GroundedQaStreamEvent(
    sourceFacts: r.sourceFacts,
    calculatedTrend: r.calculatedTrend,
    textChunk: r.educationalExplanation,
    accumulatedText: r.educationalExplanation,
    isDone: true,
    engineUsed: r.engineUsed,
  );

  /// Facts from SQL/FTS rows -> writer -> checks -> citation swap, or the
  /// template answer.
  Future<GroundedAnswer> _groundedAnswer(
    String query,
    List<ObservationEntry> observations,
    List<CitedFact> citations,
  ) {
    final facts = FactBuilder.fromObservations(db, profileId, observations);
    return answerer!.answer(
      WriterRequest(
        purpose: ConsentPurpose.explain,
        profileId: profileId,
        task: WriterTask.answer,
        question: query,
        facts: facts,
      ),
      marker: _sourceMarker(citations),
    );
  }

  /// "[n]" for a fact: n is the number of its entry in the sources list the
  /// chat shows under the answer (the order of [citations]). The report's
  /// name and date are in that list, so the text carries the link only.
  static String? Function(Fact) _sourceMarker(List<CitedFact> citations) =>
      (f) {
        final i = citations.indexWhere(
          (c) => c.observationId == f.observationId,
        );
        return i < 0 ? null : '[${i + 1}]';
      };

  /// Executes Q&A on user query enforcing hybrid retrieval, citation verification, and safety filtering
  Future<GroundedQaResponse> answerQuestion(
    String query, {
    List<ChatMessageEntry>? history,
  }) async {
    final engine = await localLlmService.resolveActiveEngine();

    // Step 1: Greeting & Vault Overview Intent Handling
    if (_isGreeting(query)) {
      return GroundedQaResponse(
        sourceFacts: [],
        educationalExplanation: _buildGreetingResponse(),
        engineUsed: engine,
      );
    }

    if (_isVaultOverviewQuery(query)) {
      final overview = _buildVaultOverviewResponse();
      return GroundedQaResponse(
        sourceFacts: overview.citations,
        educationalExplanation: overview.text,
        engineUsed: engine,
      );
    }

    if (_isDoctorDiscussionQuery(query)) {
      return GroundedQaResponse(
        sourceFacts: [],
        educationalExplanation: _buildDoctorDiscussionResponse(history),
        engineUsed: engine,
      );
    }

    // Step 1b: Safety Evaluation Guardrail on User Query (Strict Non-SaMD Boundary)
    final safetyEval = SafetyGuardrail.evaluate(text: query, isUserQuery: true);
    if (!safetyEval.isSafe) {
      return GroundedQaResponse(
        sourceFacts: [],
        educationalExplanation: safetyEval.sanitizedText,
        safetyDisclaimer: AppConstants.generalSafetyDisclaimer,
        isDeflected: true,
        engineUsed: engine,
      );
    }

    // Conversational Intent: Worry, Danger & Interpretation inquiries ("Is this dangerous?")
    if (_isWorryOrInterpretation(query)) {
      final worryResp = _buildWorryResponse(query, history);
      return GroundedQaResponse(
        sourceFacts: worryResp.citations,
        educationalExplanation: worryResp.text,
        engineUsed: engine,
      );
    }

    if (_isIdentityOrHelp(query)) {
      return GroundedQaResponse(
        sourceFacts: [],
        educationalExplanation: _buildHelpResponse(),
        engineUsed: engine,
      );
    }

    if (_isGratitude(query)) {
      return GroundedQaResponse(
        sourceFacts: [],
        educationalExplanation: _buildGratitudeResponse(),
        engineUsed: engine,
      );
    }

    // Conversational Intent: Elaboration / Follow-up ("Tell me more", "Explain this")
    if (_isElaborationQuery(query) && history != null && history.isNotEmpty) {
      final elabResp = _buildElaborationResponse(history);
      if (elabResp != null) {
        return GroundedQaResponse(
          sourceFacts: elabResp.citations,
          educationalExplanation: elabResp.text,
          engineUsed: engine,
        );
      }
    }

    // General health questions never look at the records (D-033).
    if (_isGeneral(query)) {
      final latest = _latestReading(query);
      return _generalResponse(
        query,
        fallback: _generalFallback(query),
        preface: latest?.line,
        sourceFacts: latest?.citations ?? const [],
      );
    }

    // Step 2: Deterministic Value Question Tool Calling (Layer A)
    // For queries like "How has my sugar changed across my last 3 reports?", "Which results outside range?"
    // Rule-based router: open questions go to report_text full-text search.
    if (answerer != null && AskRouter(dictionary).route(query) == AskRoute.fts) {
      return _answerOpenQuestion(query);
    }

    final toolDispatcher = QaToolDispatcher(
      db: db,
      dictionary: dictionary,
      profileId: profileId,
    );
    final toolResult = toolDispatcher.tryDispatch(query);
    if (toolResult != null) {
      if (toolResult.observations.isEmpty) {
        final explanation = toolResult.educationalContext != null
            ? '${toolResult.factualSummary}\n\n**Clinical Context:** ${toolResult.educationalContext}'
            : toolResult.factualSummary;
        if (_generalForEmptyTool(toolResult)) {
          return _generalResponse(
            _aboutTest(toolResult),
            fallback: explanation,
            preface: noResultsForTest,
          );
        }
        return GroundedQaResponse(
          sourceFacts: [],
          educationalExplanation: explanation,
          uncertaintyNote: 'You can import additional reports using the Add Document button on the Timeline.',
          engineUsed: engine,
        );
      }

      final factStatements = toolResult.citations.map((c) => c.statement).toList();
      final trendStr = toolResult.trend != null
          ? '${toolResult.trend!.canonicalCode}: ${toolResult.trend!.deltaFromPrevious != null && toolResult.trend!.deltaFromPrevious! >= 0 ? "+" : ""}${toolResult.trend!.deltaFromPrevious?.toStringAsFixed(1) ?? ""} ${toolResult.trend!.unit ?? ""} (${toolResult.trend!.percentChangeFromPrevious?.toStringAsFixed(1) ?? "0"}%) change'
          : null;

      if (answerer != null) {
        final g = await _groundedAnswer(
          query,
          toolResult.observations,
          toolResult.citations,
        );
        return GroundedQaResponse(
          sourceFacts: toolResult.citations,
          calculatedTrend: toolResult.trend,
          educationalExplanation: g.text,
          engineUsed: g.engine,
        );
      }

      String educationalText = '';
      try {
        final chunks = await localLlmService
            .streamEducationalExplanation(
              userQuery: query,
              verifiedFacts: factStatements,
              calculatedTrend: trendStr,
              dictionaryDescription: toolResult.educationalContext,
            )
            .toList();
        educationalText = chunks.join().trim();
      } catch (_) {
        educationalText = toolResult.factualSummary;
      }

      if (educationalText.isEmpty) {
        educationalText = toolResult.factualSummary;
      }

      return GroundedQaResponse(
        sourceFacts: toolResult.citations,
        calculatedTrend: toolResult.trend,
        educationalExplanation: educationalText,
        engineUsed: engine,
      );
    }

    // A value question no SQL tool could answer: try the report text.
    if (answerer != null) return _answerOpenQuestion(query);

    // Step 3: Hybrid Retrieval - Determine targeted canonical code from query
    final canonicalCode = dictionary.matchCanonicalCode(query);

    List<ObservationEntry> matchingObservations = [];
    if (canonicalCode != null) {
      matchingObservations = db.getObservationsByCanonicalCode(canonicalCode, profileId: profileId);
    } else {
      // Step 2b: Lexical & FTS5 Retrieval
      final ftsMatches = db.searchOcrFts(query, profileId: profileId);
      final ftsDocIds = ftsMatches.map((m) => m['doc_id'] as String).toSet();

      // General keyword & token search over all observations in vault
      final allDocs = db.getAllDocuments(profileId: profileId);
      final allObs = allDocs.expand((d) => db.getObservationsForDocument(d.id, profileId: profileId)).toList();
      final qLower = query.toLowerCase();
      final qWords = qLower.split(RegExp(r'\s+')).where((w) => w.length >= 3).toList();

      for (final obs in allObs) {
        final rawLower = obs.rawTestName.toLowerCase();
        final codeLower = obs.canonicalCode.toLowerCase();
        final isFtsHit = ftsDocIds.contains(obs.docId);

        if (isFtsHit ||
            qLower.contains(rawLower) ||
            qLower.contains(codeLower) ||
            rawLower.split(RegExp(r'\s+')).any((rw) => rw.length >= 4 && qLower.contains(rw)) ||
            qWords.any((qw) => rawLower.contains(qw) || codeLower.contains(qw))) {
          if (!matchingObservations.any((existing) => existing.id == obs.id)) {
            matchingObservations.add(obs);
          }
        }
      }
    }

    if (matchingObservations.isEmpty) {
      // Check medications
      final meds = db.getAllMedications(profileId: profileId);
      final matchingMeds = meds
          .where(
            (m) =>
                query.toLowerCase().contains(m.drugNameRaw.toLowerCase()) ||
                (m.genericName != null &&
                    query.toLowerCase().contains(m.genericName!.toLowerCase())),
          )
          .toList();

      if (matchingMeds.isNotEmpty) {
        final facts = matchingMeds.map((m) {
          final doc = db.getDocumentById(m.docId, profileId: profileId);
          final provider = doc?.providerName ?? 'Prescription';
          return CitedFact(
            statement:
                '${m.drugNameRaw} (${m.dosage ?? ""}, ${m.frequency ?? ""}) from $provider',
            observationId: m.id,
            documentId: m.docId,
            pageNum: m.pageNum,
            boundingBox: m.boundingBox,
          );
        }).toList();

        return GroundedQaResponse(
          sourceFacts: facts,
          educationalExplanation:
              'Found ${facts.length} medication record(s) matching your inquiry.',
          engineUsed: engine,
        );
      }

      // Check if query asks about a known biomarker from dictionary even if not yet in vault
      final matchedCode = dictionary.matchCanonicalCode(query);
      if (matchedCode != null) {
        final def = dictionary.getDefinition(matchedCode);
        if (def != null) {
          final refRange = def.refLow != null && def.refHigh != null
              ? ' [Standard Ref: ${def.refLow} - ${def.refHigh} ${def.canonicalUnit}]'
              : '';
          return GroundedQaResponse(
            sourceFacts: [],
            educationalExplanation:
                '**${def.name}**$refRange\n\n${def.description}\n\n'
                'No medical records matching "$query" were found in your encrypted vault. You can import additional records anytime from the Timeline tab.',
            uncertaintyNote: 'You can import additional reports using the Add Document button on the Timeline.',
            engineUsed: engine,
          );
        }
      }

      // Check if the query is a natural conversational question vs an explicit test name search
      final qLower = query.toLowerCase().trim();
      final isConversationalSentence = qLower.split(RegExp(r'\s+')).length >= 3 ||
          qLower.startsWith('why') ||
          qLower.startsWith('how') ||
          qLower.startsWith('what') ||
          qLower.startsWith('is') ||
          qLower.startsWith('can') ||
          qLower.startsWith('does') ||
          qLower.startsWith('will') ||
          qLower.startsWith('tell me');

      if (isConversationalSentence) {
        return GroundedQaResponse(
          sourceFacts: [],
          educationalExplanation:
              'I searched your encrypted health records, but didn\'t find any observations matching your question.\n\n'
              'If you are inquiring about a specific test, try mentioning the biomarker directly (such as *blood sugar*, *HbA1c*, *cholesterol*, or *TSH*). '
              'You can also ask *"What can you do?"* to see example questions.',
          uncertaintyNote: 'You can import additional reports using the Add Document button on the Timeline.',
          engineUsed: engine,
        );
      }

      return GroundedQaResponse(
        sourceFacts: [],
        educationalExplanation:
            'No medical records matching "$query" were found in your encrypted vault.',
        uncertaintyNote: 'You can import additional reports using the Add Document button on the Timeline.',
        engineUsed: engine,
      );
    }

    // Step 3: Verified Citation Extraction
    final verifiedFacts = <CitedFact>[];
    for (final obs in matchingObservations) {
      final doc = db.getDocumentById(obs.docId, profileId: profileId);
      if (doc != null) {
        final provider = doc.providerName != null
            ? ' (${doc.providerName})'
            : '';
        final dateStr = DateTime.fromMillisecondsSinceEpoch(obs.observedAt)
            .toString()
            .split(' ')[0];
        final statement =
            '${obs.rawTestName} was ${obs.valueText} ${obs.unit ?? ""} on $dateStr$provider';

        verifiedFacts.add(
          CitedFact(
            statement: statement,
            observationId: obs.id,
            documentId: obs.docId,
            pageNum: obs.pageNum,
            boundingBox: obs.boundingBox,
          ),
        );
      }
    }

    // Step 4: Calculate Trend if >= 2 entries
    BiomarkerTrendSummary? trendSummary;
    if (matchingObservations.length >= 2) {
      final trends = TrendCalculator.computeTrends(
        matchingObservations,
        minCount: 2,
      );
      if (trends.isNotEmpty) {
        trendSummary = trends.first;
      }
    }

    // Step 5: Educational Context & Local AI Synthesis
    final def = canonicalCode != null
        ? dictionary.getDefinition(canonicalCode)
        : null;
    final dictDesc = def != null && def.description.isNotEmpty
        ? '${def.name}: ${def.description}'
        : null;

    final factStatements = verifiedFacts.map((f) => f.statement).toList();
    final trendStr = trendSummary != null
        ? '${trendSummary.canonicalCode}: ${trendSummary.deltaFromPrevious != null && trendSummary.deltaFromPrevious! >= 0 ? "+" : ""}${trendSummary.deltaFromPrevious?.toStringAsFixed(1) ?? ""} ${trendSummary.unit ?? ""} (${trendSummary.percentChangeFromPrevious?.toStringAsFixed(1) ?? "0"}%) change'
        : null;

    String educationalText = '';
    try {
      final chunks = await localLlmService
          .streamEducationalExplanation(
            userQuery: query,
            verifiedFacts: factStatements,
            calculatedTrend: trendStr,
            dictionaryDescription: dictDesc,
          )
          .toList();
      educationalText = chunks.join().trim();
    } catch (_) {
      educationalText = dictDesc ?? 'Observational data extracted from your uploaded laboratory reports.';
    }

    if (educationalText.isEmpty) {
      educationalText = dictDesc ?? 'Observational data extracted from your uploaded laboratory reports.';
    }

    return GroundedQaResponse(
      sourceFacts: verifiedFacts,
      calculatedTrend: trendSummary,
      educationalExplanation: educationalText,
      engineUsed: engine,
    );
  }

  /// Streams real-time token-by-token question response containing structured citations,
  /// calculated trends, and narrative explanation.
  Stream<GroundedQaStreamEvent> streamQuestionResponse(
    String query, {
    List<ChatMessageEntry>? history,
  }) async* {
    final engine = await localLlmService.resolveActiveEngine();

    // Step 1: Greeting & Conversational Intents
    if (_isGreeting(query)) {
      yield* _streamStaticText(
        text: _buildGreetingResponse(),
        engine: engine,
      );
      return;
    }

    if (_isVaultOverviewQuery(query)) {
      final overview = _buildVaultOverviewResponse();
      yield* _streamStaticText(
        text: overview.text,
        citations: overview.citations,
        engine: engine,
      );
      return;
    }

    if (_isDoctorDiscussionQuery(query)) {
      yield* _streamStaticText(
        text: _buildDoctorDiscussionResponse(history),
        engine: engine,
      );
      return;
    }

    // Step 1b: Safety Evaluation Guardrail
    final safetyEval = SafetyGuardrail.evaluate(text: query, isUserQuery: true);
    if (!safetyEval.isSafe) {
      yield* _streamStaticText(
        text: safetyEval.sanitizedText,
        isDeflected: true,
        engine: engine,
      );
      return;
    }

    if (_isWorryOrInterpretation(query)) {
      final worryResp = _buildWorryResponse(query, history);
      yield* _streamStaticText(
        text: worryResp.text,
        citations: worryResp.citations,
        engine: engine,
      );
      return;
    }

    if (_isIdentityOrHelp(query)) {
      yield* _streamStaticText(
        text: _buildHelpResponse(),
        engine: engine,
      );
      return;
    }

    if (_isGratitude(query)) {
      yield* _streamStaticText(
        text: _buildGratitudeResponse(),
        engine: engine,
      );
      return;
    }

    if (_isElaborationQuery(query) && history != null && history.isNotEmpty) {
      final elabResp = _buildElaborationResponse(history);
      if (elabResp != null) {
        yield* _streamStaticText(
          text: elabResp.text,
          citations: elabResp.citations,
          engine: engine,
        );
        return;
      }
    }

    // General health questions never look at the records (D-033).
    if (_isGeneral(query)) {
      final latest = _latestReading(query);
      yield* _streamGeneral(
        query,
        fallback: _generalFallback(query),
        preface: latest?.line,
        sourceFacts: latest?.citations ?? const [],
      );
      return;
    }

    // Step 2: Deterministic Value Question Tool Calling
    if (answerer != null && AskRouter(dictionary).route(query) == AskRoute.fts) {
      yield* _streamOpenQuestion(query, engine);
      return;
    }

    final toolDispatcher = QaToolDispatcher(
      db: db,
      dictionary: dictionary,
      profileId: profileId,
    );
    final toolResult = toolDispatcher.tryDispatch(query);
    if (toolResult != null) {
      if (toolResult.observations.isEmpty) {
        final explanation = toolResult.educationalContext != null
            ? '${toolResult.factualSummary}\n\n**Clinical Context:** ${toolResult.educationalContext}'
            : toolResult.factualSummary;
        if (_generalForEmptyTool(toolResult)) {
          yield* _streamGeneral(
            _aboutTest(toolResult),
            fallback: explanation,
            preface: noResultsForTest,
          );
          return;
        }
        yield* _streamStaticText(
          text: explanation,
          engine: engine,
        );
        return;
      }

      final factStatements = toolResult.citations.map((c) => c.statement).toList();
      final trendStr = toolResult.trend != null
          ? '${toolResult.trend!.canonicalCode}: ${toolResult.trend!.deltaFromPrevious != null && toolResult.trend!.deltaFromPrevious! >= 0 ? "+" : ""}${toolResult.trend!.deltaFromPrevious?.toStringAsFixed(1) ?? ""} ${toolResult.trend!.unit ?? ""} (${toolResult.trend!.percentChangeFromPrevious?.toStringAsFixed(1) ?? "0"}%) change'
          : null;

      // Yield initial event with citations and trend immediately
      yield GroundedQaStreamEvent(
        sourceFacts: toolResult.citations,
        calculatedTrend: toolResult.trend,
        textChunk: '',
        accumulatedText: '',
        isDone: false,
        engineUsed: engine,
      );

      if (answerer != null) {
        yield* _streamGrounded(
          query,
          toolResult.observations,
          citations: toolResult.citations,
          trend: toolResult.trend,
        );
        return;
      }

      final buffer = StringBuffer();
      try {
        await for (final token in localLlmService.streamEducationalExplanation(
          userQuery: query,
          verifiedFacts: factStatements,
          calculatedTrend: trendStr,
          dictionaryDescription: toolResult.educationalContext,
        )) {
          buffer.write(token);
          yield GroundedQaStreamEvent(
            sourceFacts: toolResult.citations,
            calculatedTrend: toolResult.trend,
            textChunk: token,
            accumulatedText: buffer.toString(),
            isDone: false,
            engineUsed: engine,
          );
        }
      } catch (_) {
        if (buffer.isEmpty) {
          buffer.write(toolResult.factualSummary);
        }
      }

      if (buffer.isEmpty) {
        buffer.write(toolResult.factualSummary);
      }

      yield GroundedQaStreamEvent(
        sourceFacts: toolResult.citations,
        calculatedTrend: toolResult.trend,
        textChunk: '',
        accumulatedText: buffer.toString().trim(),
        isDone: true,
        engineUsed: engine,
      );
      return;
    }

    if (answerer != null) {
      yield* _streamOpenQuestion(query, engine);
      return;
    }

    // Step 3: Hybrid Retrieval
    final canonicalCode = dictionary.matchCanonicalCode(query);
    List<ObservationEntry> matchingObservations = [];
    if (canonicalCode != null) {
      matchingObservations = db.getObservationsByCanonicalCode(canonicalCode, profileId: profileId);
    } else {
      final ftsMatches = db.searchOcrFts(query, profileId: profileId);
      final ftsDocIds = ftsMatches.map((m) => m['doc_id'] as String).toSet();
      final allDocs = db.getAllDocuments(profileId: profileId);
      final allObs = allDocs.expand((d) => db.getObservationsForDocument(d.id, profileId: profileId)).toList();
      final qLower = query.toLowerCase();
      final qWords = qLower.split(RegExp(r'\s+')).where((w) => w.length >= 3).toList();

      for (final obs in allObs) {
        final rawLower = obs.rawTestName.toLowerCase();
        final codeLower = obs.canonicalCode.toLowerCase();
        final isFtsHit = ftsDocIds.contains(obs.docId);

        if (isFtsHit ||
            qLower.contains(rawLower) ||
            qLower.contains(codeLower) ||
            rawLower.split(RegExp(r'\s+')).any((rw) => rw.length >= 4 && qLower.contains(rw)) ||
            qWords.any((qw) => rawLower.contains(qw) || codeLower.contains(qw))) {
          if (!matchingObservations.any((existing) => existing.id == obs.id)) {
            matchingObservations.add(obs);
          }
        }
      }
    }

    if (matchingObservations.isEmpty) {
      // Check medications
      final meds = db.getAllMedications(profileId: profileId);
      final matchingMeds = meds
          .where(
            (m) =>
                query.toLowerCase().contains(m.drugNameRaw.toLowerCase()) ||
                (m.genericName != null &&
                    query.toLowerCase().contains(m.genericName!.toLowerCase())),
          )
          .toList();

      if (matchingMeds.isNotEmpty) {
        final facts = matchingMeds.map((m) {
          final doc = db.getDocumentById(m.docId, profileId: profileId);
          final provider = doc?.providerName ?? 'Prescription';
          return CitedFact(
            statement:
                '${m.drugNameRaw} (${m.dosage ?? ""}, ${m.frequency ?? ""}) from $provider',
            observationId: m.id,
            documentId: m.docId,
            pageNum: m.pageNum,
            boundingBox: m.boundingBox,
          );
        }).toList();

        yield* _streamStaticText(
          text: 'Found ${facts.length} medication record(s) matching your inquiry.',
          citations: facts,
          engine: engine,
        );
        return;
      }

      // Biomarker definition in dictionary
      final matchedCode = dictionary.matchCanonicalCode(query);
      if (matchedCode != null) {
        final def = dictionary.getDefinition(matchedCode);
        if (def != null) {
          final refRange = def.refLow != null && def.refHigh != null
              ? ' [Standard Ref: ${def.refLow} - ${def.refHigh} ${def.canonicalUnit}]'
              : '';
          yield* _streamStaticText(
            text: '**${def.name}**$refRange\n\n${def.description}\n\n'
                'No medical records matching "$query" were found in your encrypted vault. You can import additional records anytime from the Timeline tab.',
            engine: engine,
          );
          return;
        }
      }

      final qLower = query.toLowerCase().trim();
      final isConversationalSentence = qLower.split(RegExp(r'\s+')).length >= 3 ||
          qLower.startsWith('why') ||
          qLower.startsWith('how') ||
          qLower.startsWith('what') ||
          qLower.startsWith('is') ||
          qLower.startsWith('can') ||
          qLower.startsWith('does') ||
          qLower.startsWith('will') ||
          qLower.startsWith('tell me');

      if (isConversationalSentence) {
        yield* _streamStaticText(
          text: 'I searched your encrypted health records, but didn\'t find any observations matching your question.\n\n'
              'If you are inquiring about a specific test, try mentioning the biomarker directly (such as *blood sugar*, *HbA1c*, *cholesterol*, or *TSH*). '
              'You can also ask *"What can you do?"* to see example questions.',
          engine: engine,
        );
        return;
      }

      yield* _streamStaticText(
        text: 'No medical records matching "$query" were found in your encrypted vault.',
        engine: engine,
      );
      return;
    }

    // Step 4: Citations & Trend Calculation
    final verifiedFacts = <CitedFact>[];
    for (final obs in matchingObservations) {
      final doc = db.getDocumentById(obs.docId, profileId: profileId);
      if (doc != null) {
        final provider = doc.providerName != null ? ' (${doc.providerName})' : '';
        final dateStr = DateTime.fromMillisecondsSinceEpoch(obs.observedAt)
            .toString()
            .split(' ')[0];
        final statement =
            '${obs.rawTestName} was ${obs.valueText} ${obs.unit ?? ""} on $dateStr$provider';

        verifiedFacts.add(
          CitedFact(
            statement: statement,
            observationId: obs.id,
            documentId: obs.docId,
            pageNum: obs.pageNum,
            boundingBox: obs.boundingBox,
          ),
        );
      }
    }

    BiomarkerTrendSummary? trendSummary;
    if (matchingObservations.length >= 2) {
      final trends = TrendCalculator.computeTrends(
        matchingObservations,
        minCount: 2,
      );
      if (trends.isNotEmpty) {
        trendSummary = trends.first;
      }
    }

    // Step 5: Educational Context & Local AI Synthesis
    final def = canonicalCode != null ? dictionary.getDefinition(canonicalCode) : null;
    final dictDesc = def != null && def.description.isNotEmpty ? '${def.name}: ${def.description}' : null;
    final factStatements = verifiedFacts.map((f) => f.statement).toList();
    final trendStr = trendSummary != null
        ? '${trendSummary.canonicalCode}: ${trendSummary.deltaFromPrevious != null && trendSummary.deltaFromPrevious! >= 0 ? "+" : ""}${trendSummary.deltaFromPrevious?.toStringAsFixed(1) ?? ""} ${trendSummary.unit ?? ""} (${trendSummary.percentChangeFromPrevious?.toStringAsFixed(1) ?? "0"}%) change'
        : null;

    // Yield initial event with citations and trend
    yield GroundedQaStreamEvent(
      sourceFacts: verifiedFacts,
      calculatedTrend: trendSummary,
      textChunk: '',
      accumulatedText: '',
      isDone: false,
      engineUsed: engine,
    );

    final buffer = StringBuffer();
    try {
      await for (final token in localLlmService.streamEducationalExplanation(
        userQuery: query,
        verifiedFacts: factStatements,
        calculatedTrend: trendStr,
        dictionaryDescription: dictDesc,
      )) {
        buffer.write(token);
        yield GroundedQaStreamEvent(
          sourceFacts: verifiedFacts,
          calculatedTrend: trendSummary,
          textChunk: token,
          accumulatedText: buffer.toString(),
          isDone: false,
          engineUsed: engine,
        );
      }
    } catch (_) {
      if (buffer.isEmpty) {
        buffer.write(dictDesc ?? 'Observational data extracted from your uploaded laboratory reports.');
      }
    }

    if (buffer.isEmpty) {
      buffer.write(dictDesc ?? 'Observational data extracted from your uploaded laboratory reports.');
    }

    yield GroundedQaStreamEvent(
      sourceFacts: verifiedFacts,
      calculatedTrend: trendSummary,
      textChunk: '',
      accumulatedText: buffer.toString().trim(),
      isDone: true,
      engineUsed: engine,
    );
  }

  Stream<GroundedQaStreamEvent> _streamStaticText({
    required String text,
    List<CitedFact> citations = const [],
    BiomarkerTrendSummary? trend,
    bool isDeflected = false,
    required AiInferenceEngine engine,
  }) async* {
    final words = text.split(' ');
    final buffer = StringBuffer();
    for (int i = 0; i < words.length; i += 2) {
      final chunk = words.skip(i).take(2).join(' ') + (i + 2 < words.length ? ' ' : '');
      buffer.write(chunk);
      yield GroundedQaStreamEvent(
        sourceFacts: citations,
        calculatedTrend: trend,
        textChunk: chunk,
        accumulatedText: buffer.toString(),
        isDone: false,
        isDeflected: isDeflected,
        engineUsed: engine,
      );
      await Future<void>.delayed(const Duration(milliseconds: 14));
    }
    yield GroundedQaStreamEvent(
      sourceFacts: citations,
      calculatedTrend: trend,
      textChunk: '',
      accumulatedText: text,
      isDone: true,
      isDeflected: isDeflected,
      engineUsed: engine,
    );
  }

  /// Streams token-by-token explanation for live generative UI chat responses
  Stream<String> streamAnswer(String query) async* {
    final response = await answerQuestion(query);
    final text = response.educationalExplanation;
    final words = text.split(' ');
    for (int i = 0; i < words.length; i += 2) {
      final chunk = words.skip(i).take(2).join(' ');
      yield i + 2 < words.length ? '$chunk ' : chunk;
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
  }

  // ---------------------------------------------------------------------------
  // Conversational Intent Helpers
  // ---------------------------------------------------------------------------

  bool _isGreeting(String query) {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return false;

    const singleGreetings = {
      'hi', 'hello', 'hey', 'hiya', 'hola', 'namaste', 'greetings', 'yo', 'sup',
    };
    if (words.length == 1 && singleGreetings.contains(words.first)) return true;

    const phraseGreetings = [
      'good morning',
      'good afternoon',
      'good evening',
      'good day',
      'how are you',
      'how are you doing',
      'how are u',
      'hows it going',
      'whats up',
      'nice to meet you',
    ];
    for (final phrase in phraseGreetings) {
      if (q == phrase || q.startsWith('$phrase ') || q.endsWith(' $phrase')) {
        return true;
      }
    }
    return false;
  }

  String _buildGreetingResponse() {
    return 'Hello! I am **Swaiva**, your private on-device health companion.\n\n'
        'I can help you review your lab reports, track biomarker trends across time, '
        'highlight out-of-range results, or prepare for your upcoming doctor visit.\n\n'
        'What would you like to check today?';
  }

  bool _isIdentityOrHelp(String query) {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
    const patterns = [
      'who are you',
      'what are you',
      'what can you do',
      'help',
      'what is swaiva',
      'tell me about yourself',
      'how does this work',
      'how do you work',
      'how to use',
      'what should i ask',
      'what can i ask',
      'what are your capabilities',
      'features',
    ];
    return patterns.any((p) => q == p || q.contains(p));
  }

  String _buildHelpResponse() {
    return 'I am **Swaiva**, your offline personal health companion. Everything is processed privately and encrypted on your phone.\n\n'
        'Here are sample questions you can ask me:\n'
        '• **Biomarker Trends**: *"How has my sugar changed across my last 3 reports?"*\n'
        '• **Out-of-Range Results**: *"Which results were outside the reference range?"*\n'
        '• **Medications**: *"When did I start atorvastatin?"*\n'
        '• **Doctor Visit Prep**: *"Prepare me for my next visit"*\n\n'
        'How can I help you today?';
  }

  bool _isGratitude(String query) {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
    const singleGratitude = {
      'thanks', 'thank you', 'thx', 'ty', 'cool', 'ok', 'okay', 'great',
      'awesome', 'got it', 'understood', 'perfect', 'bye', 'goodbye',
    };
    if (singleGratitude.contains(q)) return true;

    const phrases = [
      'thank you so much',
      'thanks a lot',
      'many thanks',
      'appreciate it',
      'thank you very much',
    ];
    return phrases.any((p) => q == p || q.contains(p));
  }

  String _buildGratitudeResponse() {
    return 'You are very welcome! Let me know if you would like to explore any other lab results, trends, or doctor visit notes.';
  }

  bool _isVaultOverviewQuery(String query) {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
    const patterns = [
      'what reports do i have',
      'what documents do i have',
      'what reports are in my vault',
      'show my reports',
      'list my reports',
      'show my records',
      'list my records',
      'what is in my vault',
      'how many reports do i have',
      'do i have any reports',
      'show my files',
    ];
    return patterns.any((p) => q == p || q.contains(p));
  }

  ({List<CitedFact> citations, String text}) _buildVaultOverviewResponse() {
    final docs = db.getAllDocuments(profileId: profileId);
    if (docs.isEmpty) {
      return (
        citations: <CitedFact>[],
        text: 'Your encrypted health vault is currently empty.\n\n'
            'You can add your lab reports, prescriptions, or discharge summaries using the **Add Document** button on the **Timeline** tab.',
      );
    }

    final citations = <CitedFact>[];
    final lines = <String>[];
    for (final doc in docs) {
      final dateStr = doc.reportDate != null
          ? DateTime.fromMillisecondsSinceEpoch(doc.reportDate!).toString().split(' ')[0]
          : 'Undated';
      final provider = doc.providerName != null ? ' (${doc.providerName})' : '';
      final line = '• **${doc.title}** on $dateStr$provider';
      lines.add(line);
      citations.add(
        CitedFact(
          statement: '${doc.title} ($dateStr$provider)',
          observationId: doc.id,
          documentId: doc.id,
          pageNum: 1,
          boundingBox: const [],
        ),
      );
    }

    final text = 'Here are the documents currently stored in your encrypted vault:\n\n'
        '${lines.join("\n")}\n\n'
        'You can ask me questions about any of the tests or values printed in these reports.';
    return (citations: citations, text: text);
  }

  bool _isWorryOrInterpretation(String query) {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
    const patterns = [
      'dangerous',
      'is this bad',
      'is it bad',
      'is that bad',
      'worry',
      'worried',
      'concerned',
      'concerning',
      'is this normal',
      'is that normal',
      'is it normal',
      'is this serious',
      'is it serious',
      'is that serious',
      'is this okay',
      'is that ok',
      'is this safe',
      'what does this mean',
      'what does that mean',
      'what does it mean',
      'what should i do',
      'why is it high',
      'why is this high',
      'why is it low',
      'why is this low',
    ];
    return patterns.any((p) => q.contains(p));
  }

  ({List<CitedFact> citations, String text}) _buildWorryResponse(
    String query,
    List<ChatMessageEntry>? history,
  ) {
    CitedFact? recentFact;
    ChatTrendSummary? recentTrend;

    if (history != null && history.isNotEmpty) {
      for (final msg in history.reversed) {
        if (msg.role == 'assistant') {
          if (msg.citations.isNotEmpty) {
            recentFact = msg.citations.first;
            recentTrend = msg.trend;
            break;
          }
        }
      }
    }

    final buffer = StringBuffer();
    final citations = <CitedFact>[];

    if (recentFact != null) {
      citations.add(recentFact);
      buffer.writeln(
        'Whether a lab result is concerning depends on your complete health profile rather than a single number in isolation.\n',
      );
      buffer.writeln('Looking at the observation we just reviewed:');
      buffer.writeln('• **${recentFact.statement}**');
      if (recentTrend != null && recentTrend.deltaFromPrevious != null) {
        final sign = recentTrend.deltaFromPrevious! >= 0 ? '+' : '';
        buffer.writeln(
          '• Trend: **$sign${recentTrend.deltaFromPrevious!.toStringAsFixed(1)} ${recentTrend.unit ?? ""} (${recentTrend.percentChangeFromPrevious?.toStringAsFixed(1) ?? "0"}%)**',
        );
      }
      buffer.writeln();
      buffer.writeln('**Understanding Reference Ranges:**');
      buffer.writeln(
        'Reference ranges printed on lab reports represent statistical population averages for healthy reference groups. '
        'A value outside the printed range is an observational indicator for your doctor to evaluate, not an emergency diagnosis or an absolute measure of danger.',
      );
      buffer.writeln();
      buffer.writeln('**Recommended Next Steps:**');
      buffer.writeln(
        '• Note down any symptoms, medications, or lifestyle changes around that test date.',
      );
      buffer.writeln(
        '• Discuss this reading with your prescribing physician so they can interpret what it means for your specific care plan.',
      );
    } else {
      buffer.writeln(
        'Whether a specific lab value is concerning depends on your individual clinical context rather than the number alone.\n',
      );
      buffer.writeln('**Key principles for understanding your reports:**');
      buffer.writeln(
        '• **Reference Ranges are Statistical Norms**: Ranges reflect population averages for that diagnostic lab. Slight variations do not automatically indicate danger.',
      );
      buffer.writeln(
        '• **Context Matters**: Hydration, fasting status, stress, medications, and recent meals can temporarily shift numbers.',
      );
      buffer.writeln(
        '• **Observations vs. Diagnoses**: Swaiva tracks objective numbers from your reports, but only a physician evaluating your full history and symptoms can determine whether a reading is clinically significant for you.',
      );
      buffer.writeln();
      buffer.writeln(
        'If you would like to examine a specific test from your records (such as **blood sugar**, **cholesterol**, or **thyroid**), let me know and I will look up your readings and printed reference ranges.',
      );
    }

    return (citations: citations, text: buffer.toString());
  }

  bool _isDoctorDiscussionQuery(String query) {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
    const patterns = [
      'ask my doctor',
      'ask the doctor',
      'ask doctor',
      'questions for doctor',
      'visit questions',
      'what to ask',
    ];
    return patterns.any((p) => q.contains(p));
  }

  String _buildDoctorDiscussionResponse(List<ChatMessageEntry>? history) {
    return 'Here are suggested questions you can discuss with your doctor at your next visit:\n\n'
        '• *"Are my recent lab values within the expected range for someone with my personal health profile?"*\n'
        '• *"Do any of the trends across my recent reports suggest we should review my current medications or diet?"*\n'
        '• *"When would you recommend my next follow-up lab test?"*\n\n'
        'Tip: You can also ask me *"Prepare me for my next visit"* to generate a comprehensive, exportable clinical visit brief.';
  }

  bool _isElaborationQuery(String query) {
    final q = query.trim().toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '');
    const patterns = [
      'tell me more',
      'explain more',
      'explain this',
      'explain that',
      'can you elaborate',
      'more details',
      'what else',
      'more info',
    ];
    return patterns.any((p) => q == p || q.contains(p));
  }

  ({List<CitedFact> citations, String text})? _buildElaborationResponse(
    List<ChatMessageEntry> history,
  ) {
    for (final msg in history.reversed) {
      if (msg.role == 'assistant' && msg.citations.isNotEmpty) {
        final facts = msg.citations;
        final buffer = StringBuffer();
        buffer.writeln('Here is additional clinical context on the observations we were discussing:\n');
        for (final f in facts) {
          buffer.writeln('• ${f.statement}');
        }
        buffer.writeln();
        buffer.writeln(
          'Laboratory reports reflect a snapshot in time. When reviewing these with your healthcare provider, '
          'it is often helpful to look at long-term trajectories rather than isolated fluctuations.',
        );
        return (citations: facts, text: buffer.toString());
      }
    }
    return null;
  }
}
