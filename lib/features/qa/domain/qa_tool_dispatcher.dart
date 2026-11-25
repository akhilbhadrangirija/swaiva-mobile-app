import '../../../core/database/app_database.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../trends/domain/trend_calculator.dart';
import 'grounded_qa_service.dart';
import '../../../core/normalizer/legacy_codes.dart';

/// Represents the deterministic output of a function/tool execution over health records.
class QaToolResult {
  final String toolName;
  final Map<String, dynamic> arguments;
  final List<ObservationEntry> observations;
  final BiomarkerTrendSummary? trend;
  final List<CitedFact> citations;
  final String factualSummary;
  final String? educationalContext;

  const QaToolResult({
    required this.toolName,
    required this.arguments,
    required this.observations,
    this.trend,
    required this.citations,
    required this.factualSummary,
    this.educationalContext,
  });
}

/// Dispatches clinical value inquiries to deterministic database tools (Layer A engine).
/// Implements POC Spec "Two answer paths: Value questions call a tool such as get_test_history(test, last_n)".
class QaToolDispatcher {
  final AppDatabase db;
  final BiomarkerDictionary dictionary;

  /// Every tool reads only this profile's records.
  final int profileId;

  QaToolDispatcher({
    required this.db,
    required this.dictionary,
    required this.profileId,
  });

  /// Evaluates query intent and executes a deterministic tool if matched.
  /// Returns null if the query is an open-ended question that should proceed to semantic/FTS retrieval.
  QaToolResult? tryDispatch(String query) {
    final qLower = query.toLowerCase().trim();

    // 1. Tool: get_test_history (trends, compare, last N values). A named
    // test comes first: "Is my glucose test high?" is about glucose, not
    // every flagged result. The history carries each reading's flag.
    final code = dictionary.matchCanonicalCode(query) ??
        (_isBiomarkerQuery(qLower) ? _resolveBiomarkerSynonym(qLower) : null);
    if (code != null) {
      final lastN = _extractLastN(qLower);
      return _executeGetTestHistory(code, lastN: lastN, originalQuery: query);
    }

    // 2. Tool: get_out_of_range_tests
    if (_isOutOfRangeQuery(qLower)) {
      return _executeGetOutOfRangeTests();
    }

    // 3. Tool: get_recent_report_summary
    if (_isRecentReportQuery(qLower)) {
      return _executeGetRecentReportSummary();
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // Tool 1: get_test_history(canonical_code, last_n)
  // ---------------------------------------------------------------------------
  QaToolResult _executeGetTestHistory(
    String canonicalCode, {
    int? lastN,
    required String originalQuery,
  }) {
    // Fetch all observations for canonical code ordered by observed_at ASC.
    // Old and dictionary spellings of the code are one test (D-032).
    final allObs = [
      for (final code in LegacyCodes.equivalents(canonicalCode))
        ...db.getObservationsByCanonicalCode(code, profileId: profileId),
    ]..sort((a, b) => a.observedAt.compareTo(b.observedAt));

    if (allObs.isEmpty) {
      final def = dictionary.getDefinition(LegacyCodes.normalise(canonicalCode));
      final testName = def?.name ?? canonicalCode;
      return QaToolResult(
        toolName: 'get_test_history',
        arguments: {'test': canonicalCode, 'last_n': lastN},
        observations: [],
        citations: [],
        factualSummary: 'No medical records matching "$testName" were found. No records for "$testName" were found in your encrypted vault.',
        educationalContext: def != null && def.description.isNotEmpty
            ? '${def.name}: ${def.description}'
            : null,
      );
    }

    // Slice to lastN if specified (e.g. "last 3 reports" -> take last 3)
    List<ObservationEntry> targetedObs = allObs;
    if (lastN != null && lastN > 0 && lastN < allObs.length) {
      targetedObs = allObs.sublist(allObs.length - lastN);
    }

    // Compute trend if >= 2 entries
    BiomarkerTrendSummary? trend;
    if (targetedObs.length >= 2) {
      final computed = TrendCalculator.computeTrends(targetedObs, minCount: 2);
      if (computed.isNotEmpty) {
        trend = computed.first;
      }
    }

    // Build verified citations linking each observation to its source document
    final citations = <CitedFact>[];
    final factLines = <String>[];

    for (final obs in targetedObs) {
      final doc = db.getDocumentById(obs.docId, profileId: profileId);
      final provider = doc?.providerName != null ? ' (${doc!.providerName})' : '';
      final dateStr = DateTime.fromMillisecondsSinceEpoch(obs.observedAt)
          .toString()
          .split(' ')[0];

      final refStr = obs.refRangeRaw != null && obs.refRangeRaw!.isNotEmpty
          ? ' [Ref: ${obs.refRangeRaw}]'
          : '';
      final statement =
          '${obs.rawTestName}: ${obs.valueText} ${obs.unit ?? ""}$refStr on $dateStr$provider';

      factLines.add('• $statement');
      citations.add(
        CitedFact(
          statement: statement,
          observationId: obs.id,
          documentId: obs.docId,
          pageNum: obs.pageNum,
          boundingBox: obs.boundingBox,
        ),
      );
    }

    final def = dictionary.getDefinition(canonicalCode);
    final defDesc = def != null && def.description.isNotEmpty
        ? '${def.name}: ${def.description}'
        : null;

    final buffer = StringBuffer();
    if (defDesc != null) {
      buffer.writeln(defDesc);
      buffer.writeln();
    }

    if (trend != null && trend.deltaFromPrevious != null) {
      final sign = trend.deltaFromPrevious! >= 0 ? '+' : '';
      final countStr = lastN != null ? 'across last $lastN reports' : 'from previous reading';
      buffer.writeln(
        'Calculated change ($countStr): $sign${trend.deltaFromPrevious!.toStringAsFixed(1)} ${trend.unit ?? ""} (${trend.percentChangeFromPrevious?.toStringAsFixed(1) ?? "0"}%)',
      );
      buffer.writeln();
    }

    buffer.writeln('Verbatim records from your lab reports:');
    for (final line in factLines) {
      buffer.writeln(line);
    }

    return QaToolResult(
      toolName: 'get_test_history',
      arguments: {'test': canonicalCode, 'last_n': lastN},
      observations: targetedObs,
      trend: trend,
      citations: citations,
      factualSummary: buffer.toString().trim(),
      educationalContext: defDesc,
    );
  }

  // ---------------------------------------------------------------------------
  // Tool 2: get_out_of_range_tests(limit)
  // ---------------------------------------------------------------------------
  QaToolResult _executeGetOutOfRangeTests({int limit = 15}) {
    final abnormals = db.getAbnormalObservations(profileId: profileId, limit: limit);

    if (abnormals.isEmpty) {
      return const QaToolResult(
        toolName: 'get_out_of_range_tests',
        arguments: {},
        observations: [],
        citations: [],
        factualSummary:
            'All extracted test results in your uploaded records fall within their printed reference ranges.',
      );
    }

    final citations = <CitedFact>[];
    final lines = <String>[];

    for (final obs in abnormals) {
      final doc = db.getDocumentById(obs.docId, profileId: profileId);
      final provider = doc?.providerName != null ? ' (${doc!.providerName})' : '';
      final dateStr = DateTime.fromMillisecondsSinceEpoch(obs.observedAt)
          .toString()
          .split(' ')[0];

      final flagStr = obs.abnormalFlag.value;
      final refStr = obs.refRangeRaw != null && obs.refRangeRaw!.isNotEmpty
          ? ' [Printed Range: ${obs.refRangeRaw}]'
          : '';
      final statement =
          '${obs.rawTestName}: ${obs.valueText} ${obs.unit ?? ""} ($flagStr)$refStr on $dateStr$provider';

      lines.add('• $statement');
      citations.add(
        CitedFact(
          statement: statement,
          observationId: obs.id,
          documentId: obs.docId,
          pageNum: obs.pageNum,
          boundingBox: obs.boundingBox,
        ),
      );
    }

    final buffer = StringBuffer();
    buffer.writeln(
      'Found ${abnormals.length} test result(s) outside printed reference ranges:',
    );
    buffer.writeln();
    for (final l in lines) {
      buffer.writeln(l);
    }
    buffer.writeln();
    buffer.writeln(
      'Note: Flags indicate values outside the reference range printed on that specific report. Always consult your physician.',
    );

    return QaToolResult(
      toolName: 'get_out_of_range_tests',
      arguments: {'limit': limit},
      observations: abnormals,
      citations: citations,
      factualSummary: buffer.toString().trim(),
    );
  }

  // ---------------------------------------------------------------------------
  // Tool 3: get_recent_report_summary
  // ---------------------------------------------------------------------------
  QaToolResult _executeGetRecentReportSummary() {
    final docs = db.getAllDocuments(profileId: profileId);
    if (docs.isEmpty) {
      return const QaToolResult(
        toolName: 'get_recent_report_summary',
        arguments: {},
        observations: [],
        citations: [],
        factualSummary: 'No documents or lab reports have been imported into your encrypted vault yet.',
      );
    }

    final latestDoc = docs.first;
    final obs = db.getObservationsForDocument(latestDoc.id, profileId: profileId);

    final citations = <CitedFact>[];
    final lines = <String>[];

    for (final o in obs) {
      final refStr = o.refRangeRaw != null && o.refRangeRaw!.isNotEmpty
          ? ' [Ref: ${o.refRangeRaw}]'
          : '';
      final statement = '${o.rawTestName}: ${o.valueText} ${o.unit ?? ""}$refStr';
      lines.add('• $statement');

      citations.add(
        CitedFact(
          statement: statement,
          observationId: o.id,
          documentId: o.docId,
          pageNum: o.pageNum,
          boundingBox: o.boundingBox,
        ),
      );
    }

    final dateStr = latestDoc.reportDate != null
        ? DateTime.fromMillisecondsSinceEpoch(latestDoc.reportDate!)
            .toString()
            .split(' ')[0]
        : 'Undated';

    final buffer = StringBuffer();
    buffer.writeln('Most recent report: ${latestDoc.title}');
    buffer.writeln('Date: $dateStr · Provider: ${latestDoc.providerName ?? "Unknown"}');
    buffer.writeln('Extracted ${obs.length} test result(s):');
    buffer.writeln();
    for (final l in lines) {
      buffer.writeln(l);
    }

    return QaToolResult(
      toolName: 'get_recent_report_summary',
      arguments: {'doc_id': latestDoc.id},
      observations: obs,
      citations: citations,
      factualSummary: buffer.toString().trim(),
    );
  }

  // ---------------------------------------------------------------------------
  // Intent & Parameter Matchers
  // ---------------------------------------------------------------------------

  /// Whole-word match, so "low" does not match "follow" or "below" and
  /// "pp" does not match "supplement". [pattern] is a regex alternation.
  static bool _has(String q, String pattern) =>
      RegExp('\\b(?:$pattern)\\b').hasMatch(q);

  bool _isOutOfRangeQuery(String q) {
    final aboutResults = _has(q, 'tests?|results?|values?|readings?');
    return _has(q, 'outside|abnormal|flagged') ||
        _has(q, r'(?:out\s+of|not\s+in)(?:\s+the)?(?:\s+normal)?\s+range') ||
        _has(q, 'high|low') && aboutResults;
  }

  bool _isRecentReportQuery(String q) {
    return _has(
      q,
      r'(?:recent|last|latest)\s+(?:reports?|tests?)|last\s+lab',
    );
  }

  bool _isBiomarkerQuery(String q) {
    return _has(
      q,
      r'sugar|glucose|hba1c|cholesterol|lipids?|thyroid|tsh|creatinine|'
      r'ha?emoglobin|platelets?|wbc|vitamin\s+d|b12',
    );
  }

  String? _resolveBiomarkerSynonym(String q) {
    if (_has(q, 'sugar|glucose')) {
      if (_has(q, r'pp|ppbs|post|post[\s-]?prandial|after\s+(?:a\s+)?meals?')) {
        return 'GLUCOSE_PP';
      }
      return 'GLUCOSE_FASTING';
    }
    if (_has(q, 'hba1c|glycated')) return 'HBA1C';
    if (_has(q, 'cholesterol|lipids?')) return 'CHOLESTEROL_TOTAL';
    if (_has(q, 'thyroid|tsh')) return 'TSH';
    if (_has(q, 'creatinine')) return 'CREATININE';
    if (_has(q, 'ha?emoglobin|hb|hgb')) return 'HEMOGLOBIN';
    if (_has(q, 'platelets?')) return 'PLATELET_COUNT';
    if (_has(q, r'vitamin\s+d')) return 'VITAMIN_D';
    if (_has(q, 'b12')) return 'VITAMIN_B12';
    return null;
  }

  int? _extractLastN(String q) {
    final match = RegExp(r'last\s+(\d+)').firstMatch(q);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    if (_has(q, 'last|latest|recent')) {
      // If user specifically says "last 3", regex caught it; if user says "my last glucose", default 1
      if (!_has(q, 'reports|tests|times')) {
        return 1;
      }
    }
    return null;
  }
}
