import 'dart:convert';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/models/chat_message_entry.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../grounded_qa_service.dart';
import '../../../../core/ai/grounding/general_answerer.dart';

/// Clinical status of a biomarker observation
enum LabStatus {
  normal,
  aboveRange,
  belowRange,
  outOfRange,
  unknown;

  String get label {
    switch (this) {
      case LabStatus.normal:
        return 'Normal';
      case LabStatus.aboveRange:
        return 'Above range';
      case LabStatus.belowRange:
        return 'Below range';
      case LabStatus.outOfRange:
        return 'Out of range';
      case LabStatus.unknown:
        return 'Recorded';
    }
  }
}

/// Strongly-typed individual lab measurement
class LabReadingModel {
  final String testName;
  final double? valueNumeric;
  final String valueText;
  final String? unit;
  final DateTime? date;
  final String? labName;
  final double? refLow;
  final double? refHigh;
  final String? refRangeRaw;
  final LabStatus status;
  final int sourceIndex;
  final String documentId;
  final int pageNum;
  final List<double> boundingBox;
  final String observationId;

  const LabReadingModel({
    required this.testName,
    this.valueNumeric,
    required this.valueText,
    this.unit,
    this.date,
    this.labName,
    this.refLow,
    this.refHigh,
    this.refRangeRaw,
    this.status = LabStatus.unknown,
    this.sourceIndex = 1,
    required this.documentId,
    this.pageNum = 1,
    this.boundingBox = const [0.0, 0.0, 1.0, 1.0],
    this.observationId = '',
  });

  String get formattedValue => unit != null && unit!.isNotEmpty
      ? '$valueText $unit'
      : valueText;

  String get formattedDate {
    if (date == null) return 'Undated';
    return DateFormat('MMM d, y').format(date!);
  }

  String? get formattedRefRange {
    if (refRangeRaw != null && refRangeRaw!.trim().isNotEmpty) {
      return refRangeRaw!.trim();
    }
    if (refLow != null && refHigh != null) {
      final unitSuffix = unit != null && unit!.isNotEmpty ? ' $unit' : '';
      return '${_formatNum(refLow!)}–${_formatNum(refHigh!)}$unitSuffix';
    }
    if (refLow != null) {
      return '> ${_formatNum(refLow!)} ${unit ?? ""}';
    }
    if (refHigh != null) {
      return '< ${_formatNum(refHigh!)} ${unit ?? ""}';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'test_name': testName,
        'value_numeric': valueNumeric,
        'value_text': valueText,
        'unit': unit,
        'date': date?.toIso8601String(),
        'lab_name': labName,
        'ref_low': refLow,
        'ref_high': refHigh,
        'ref_range_raw': refRangeRaw,
        'status': status.name,
        'source_index': sourceIndex,
        'document_id': documentId,
        'page_num': pageNum,
        'bounding_box': boundingBox,
        'observation_id': observationId,
      };

  factory LabReadingModel.fromJson(Map<String, dynamic> json) {
    DateTime? parsedDate;
    if (json['date'] != null) {
      parsedDate = DateTime.tryParse(json['date'] as String);
    }

    LabStatus parsedStatus = LabStatus.unknown;
    if (json['status'] != null) {
      final s = json['status'] as String;
      parsedStatus = LabStatus.values.firstWhere(
        (e) => e.name.toLowerCase() == s.toLowerCase(),
        orElse: () => LabStatus.unknown,
      );
    }

    return LabReadingModel(
      testName: json['test_name'] as String? ?? 'Lab Result',
      valueNumeric: (json['value_numeric'] as num?)?.toDouble(),
      valueText: json['value_text'] as String? ??
          (json['value_numeric']?.toString() ?? ''),
      unit: json['unit'] as String?,
      date: parsedDate,
      labName: json['lab_name'] as String?,
      refLow: (json['ref_low'] as num?)?.toDouble(),
      refHigh: (json['ref_high'] as num?)?.toDouble(),
      refRangeRaw: json['ref_range_raw'] as String?,
      status: parsedStatus,
      sourceIndex: (json['source_index'] as num?)?.toInt() ?? 1,
      documentId: json['document_id'] as String? ?? '',
      pageNum: (json['page_num'] as num?)?.toInt() ?? 1,
      boundingBox: (json['bounding_box'] as List?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const [0.0, 0.0, 1.0, 1.0],
      observationId: json['observation_id'] as String? ?? '',
    );
  }

  static String _formatNum(double n) {
    if (n == n.roundToDouble()) {
      return n.toInt().toString();
    }
    return n.toStringAsFixed(1);
  }
}

/// Deterministic numerical trend metrics between readings
class TrendInsightModel {
  final String comparisonPeriod; // e.g., "Between latest 2 readings"
  final String testName;
  final String? unit;
  final double delta;
  final double? percentChange;
  final double previousValue;
  final double latestValue;
  final DateTime? previousDate;
  final DateTime? latestDate;
  final double? overallDelta;
  final double? overallPercentChange;
  final double? earliestValue;
  final DateTime? earliestDate;
  final int totalReadings;

  const TrendInsightModel({
    required this.comparisonPeriod,
    required this.testName,
    this.unit,
    required this.delta,
    this.percentChange,
    required this.previousValue,
    required this.latestValue,
    this.previousDate,
    this.latestDate,
    this.overallDelta,
    this.overallPercentChange,
    this.earliestValue,
    this.earliestDate,
    required this.totalReadings,
  });

  bool get isIncrease => delta > 0;
  bool get isDecrease => delta < 0;
  bool get isUnchanged => delta == 0;

  String get formattedDelta {
    final sign = delta > 0 ? '+' : '';
    final unitSuffix = unit != null && unit!.isNotEmpty ? ' $unit' : '';
    return '$sign${_formatNum(delta)}$unitSuffix';
  }

  String get formattedComparison {
    final prevStr = _formatNum(previousValue);
    final latStr = _formatNum(latestValue);
    final unitSuffix = unit != null && unit!.isNotEmpty ? ' $unit' : '';
    final pctStr = percentChange != null
        ? ' · ${(percentChange! >= 0 ? "+" : "")}${percentChange!.toStringAsFixed(1)}%'
        : '';
    return '$prevStr → $latStr$unitSuffix$pctStr';
  }

  String? get formattedOverall {
    if (totalReadings <= 2 || earliestValue == null || overallDelta == null) {
      return null;
    }
    final earStr = _formatNum(earliestValue!);
    final latStr = _formatNum(latestValue);
    final sign = overallDelta! > 0 ? '+' : '';
    final unitSuffix = unit != null && unit!.isNotEmpty ? ' $unit' : '';
    final pctStr = overallPercentChange != null
        ? ' (${(overallPercentChange! >= 0 ? "+" : "")}${overallPercentChange!.toStringAsFixed(1)}%)'
        : '';
    return 'Across all $totalReadings readings: $earStr → $latStr$unitSuffix · $sign${_formatNum(overallDelta!)}$pctStr';
  }

  Map<String, dynamic> toJson() => {
        'comparison_period': comparisonPeriod,
        'test_name': testName,
        'unit': unit,
        'delta': delta,
        'percent_change': percentChange,
        'previous_value': previousValue,
        'latest_value': latestValue,
        'previous_date': previousDate?.toIso8601String(),
        'latest_date': latestDate?.toIso8601String(),
        'overall_delta': overallDelta,
        'overall_percent_change': overallPercentChange,
        'earliest_value': earliestValue,
        'earliest_date': earliestDate?.toIso8601String(),
        'total_readings': totalReadings,
      };

  factory TrendInsightModel.fromJson(Map<String, dynamic> json) {
    return TrendInsightModel(
      comparisonPeriod: json['comparison_period'] as String? ?? 'Between latest readings',
      testName: json['test_name'] as String? ?? '',
      unit: json['unit'] as String?,
      delta: (json['delta'] as num?)?.toDouble() ?? 0.0,
      percentChange: (json['percent_change'] as num?)?.toDouble(),
      previousValue: (json['previous_value'] as num?)?.toDouble() ?? 0.0,
      latestValue: (json['latest_value'] as num?)?.toDouble() ?? 0.0,
      previousDate: json['previous_date'] != null
          ? DateTime.tryParse(json['previous_date'] as String)
          : null,
      latestDate: json['latest_date'] != null
          ? DateTime.tryParse(json['latest_date'] as String)
          : null,
      overallDelta: (json['overall_delta'] as num?)?.toDouble(),
      overallPercentChange:
          (json['overall_percent_change'] as num?)?.toDouble(),
      earliestValue: (json['earliest_value'] as num?)?.toDouble(),
      earliestDate: json['earliest_date'] != null
          ? DateTime.tryParse(json['earliest_date'] as String)
          : null,
      totalReadings: (json['total_readings'] as num?)?.toInt() ?? 2,
    );
  }

  static String _formatNum(double n) {
    if (n == n.roundToDouble()) {
      return n.toInt().toString();
    }
    return n.toStringAsFixed(1);
  }
}

/// Source document citation reference
class SourceCitationModel {
  final int index;
  final String labName;
  final DateTime? date;
  final int pageNum;
  final String documentId;
  final List<double> boundingBox;
  final String observationId;

  const SourceCitationModel({
    required this.index,
    required this.labName,
    this.date,
    required this.pageNum,
    required this.documentId,
    this.boundingBox = const [0.0, 0.0, 1.0, 1.0],
    this.observationId = '',
  });

  String get formattedCitation {
    final dateStr = date != null ? DateFormat('MMM d, y').format(date!) : 'Undated';
    return '$labName · $dateStr · Page $pageNum';
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'lab_name': labName,
        'date': date?.toIso8601String(),
        'page_num': pageNum,
        'document_id': documentId,
        'bounding_box': boundingBox,
        'observation_id': observationId,
      };

  factory SourceCitationModel.fromJson(Map<String, dynamic> json) {
    return SourceCitationModel(
      index: (json['index'] as num?)?.toInt() ?? 1,
      labName: json['lab_name'] as String? ?? 'Medical Report',
      date: json['date'] != null ? DateTime.tryParse(json['date'] as String) : null,
      pageNum: (json['page_num'] as num?)?.toInt() ?? 1,
      documentId: json['document_id'] as String? ?? '',
      boundingBox: (json['bounding_box'] as List?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const [0.0, 0.0, 1.0, 1.0],
      observationId: json['observation_id'] as String? ?? '',
    );
  }
}

/// Section grouping longitudinal lab readings
class LabTrendSectionModel {
  final String title;
  final String? unit;
  final bool hasCommonReferenceRange;
  final String? commonReferenceRange;
  final List<LabReadingModel> readings;
  final TrendInsightModel? trend;

  const LabTrendSectionModel({
    required this.title,
    this.unit,
    required this.hasCommonReferenceRange,
    this.commonReferenceRange,
    required this.readings,
    this.trend,
  });

  Map<String, dynamic> toJson() => {
        'type': 'lab_trend',
        'title': title,
        'unit': unit,
        'has_common_reference_range': hasCommonReferenceRange,
        'common_reference_range': commonReferenceRange,
        'readings': readings.map((r) => r.toJson()).toList(),
        'trend': trend?.toJson(),
      };

  factory LabTrendSectionModel.fromJson(Map<String, dynamic> json) {
    final readingsList = (json['readings'] as List? ?? [])
        .map((r) => LabReadingModel.fromJson(r as Map<String, dynamic>))
        .toList();

    TrendInsightModel? trendModel;
    if (json['trend'] != null && json['trend'] is Map<String, dynamic>) {
      trendModel = TrendInsightModel.fromJson(json['trend'] as Map<String, dynamic>);
    }

    return LabTrendSectionModel(
      title: json['title'] as String? ?? 'Lab History',
      unit: json['unit'] as String?,
      hasCommonReferenceRange: json['has_common_reference_range'] as bool? ?? false,
      commonReferenceRange: json['common_reference_range'] as String?,
      readings: readingsList,
      trend: trendModel,
    );
  }
}

/// Primary structured health response model for clinical Q&A
class StructuredHealthResponse {
  final String? summary;
  final List<LabTrendSectionModel> labSections;
  final List<SourceCitationModel> sources;
  final String disclaimer;
  final String? calculationDetails;
  final bool isDeflected;
  final bool isConversational;
  final String rawText;

  const StructuredHealthResponse({
    this.summary,
    this.labSections = const [],
    this.sources = const [],
    this.disclaimer =
        'These results are an objective summary of your uploaded lab reports. Discuss them with your healthcare provider to understand their significance for your care.',
    this.calculationDetails,
    this.isDeflected = false,
    this.isConversational = false,
    required this.rawText,
  });

  bool get hasLabResults => labSections.isNotEmpty && labSections.any((s) => s.readings.isNotEmpty);
  bool get hasTrend => labSections.any((s) => s.trend != null);
  bool get hasSources => sources.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'sections': labSections.map((s) => s.toJson()).toList(),
        'sources': sources.map((s) => s.toJson()).toList(),
        'disclaimer': disclaimer,
        'calculation_details': calculationDetails,
        'is_deflected': isDeflected,
        'is_conversational': isConversational,
      };

  factory StructuredHealthResponse.fromJson(Map<String, dynamic> json) {
    return StructuredHealthResponse._fromJsonMap(
      json,
      ChatMessageEntry(
        id: 'json_parsed',
        role: 'assistant',
        content: jsonEncode(json),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  /// Parses any ChatMessageEntry (JSON, Markdown, or legacy turn) with graceful fallback
  /// Under a general answer (D-031): it is not a summary of the reports.
  static const generalDisclaimer =
      'General health information, not medical advice and not from your '
      'reports. Ask your doctor what it means for you.';

  factory StructuredHealthResponse.fromMessage(
    ChatMessageEntry msg, {
    AppDatabase? db,
    int? profileId,
  }) {
    final r = StructuredHealthResponse._fromMessage(
      msg,
      db: db,
      profileId: profileId,
    );
    if (!msg.content.contains(GeneralAnswerer.label)) return r;
    return StructuredHealthResponse(
      summary: r.summary,
      labSections: r.labSections,
      sources: r.sources,
      disclaimer: generalDisclaimer,
      calculationDetails: r.calculationDetails,
      isDeflected: r.isDeflected,
      isConversational: r.isConversational,
      rawText: r.rawText,
    );
  }

  factory StructuredHealthResponse._fromMessage(
    ChatMessageEntry msg, {
    AppDatabase? db,
    int? profileId,
  }) {
    // 1. Deflected safety responses
    if (msg.isDeflected) {
      return StructuredHealthResponse(
        summary: msg.content,
        disclaimer:
            'These results are an objective summary of your uploaded lab reports. Discuss them with your healthcare provider to understand their significance for your care.',
        isDeflected: true,
        isConversational: true,
        rawText: msg.content,
      );
    }

    // 2. Try JSON parsing if content looks like JSON
    final trimmed = msg.content.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          return StructuredHealthResponse._fromJsonMap(decoded, msg);
        }
      } catch (_) {}
    }

    // 3. Conversational check (no citations, no trend, no lab results)
    if (msg.citations.isEmpty && msg.trend == null) {
      return StructuredHealthResponse(
        summary: msg.content,
        disclaimer:
            'These results are an objective summary of your uploaded lab reports. Discuss them with your healthcare provider to understand their significance for your care.',
        isDeflected: false,
        isConversational: true,
        rawText: msg.content,
      );
    }

    // 4. Construct from citations, trend, and content
    return _buildFromCitationsAndTrend(msg, db, profileId);
  }

  factory StructuredHealthResponse._fromJsonMap(
    Map<String, dynamic> json,
    ChatMessageEntry msg,
  ) {
    final sections = (json['sections'] as List? ?? [])
        .map((s) => LabTrendSectionModel.fromJson(s as Map<String, dynamic>))
        .toList();

    final sources = (json['sources'] as List? ?? [])
        .map((s) => SourceCitationModel.fromJson(s as Map<String, dynamic>))
        .toList();

    return StructuredHealthResponse(
      summary: json['summary'] as String?,
      labSections: sections,
      sources: sources.isNotEmpty ? sources : _buildSourcesFromCitations(msg.citations),
      disclaimer: json['disclaimer'] as String? ??
          'These results are an objective summary of your uploaded lab reports. Discuss them with your healthcare provider to understand their significance for your care.',
      calculationDetails: json['calculation_details'] as String?,
      isDeflected: json['is_deflected'] as bool? ?? msg.isDeflected,
      isConversational: json['is_conversational'] as bool? ?? false,
      rawText: msg.content,
    );
  }

  static StructuredHealthResponse _buildFromCitationsAndTrend(
    ChatMessageEntry msg,
    AppDatabase? db,
    int? profileId,
  ) {
    final sources = _buildSourcesFromCitations(msg.citations);

    // Extract individual readings from citations / statements
    final readings = <LabReadingModel>[];
    for (int i = 0; i < msg.citations.length; i++) {
      final fact = msg.citations[i];
      final reading = _parseReadingFromFact(fact, sourceIndex: i + 1, db: db, profileId: profileId);
      readings.add(reading);
    }

    // Sort readings chronologically if dates are present
    readings.sort((a, b) {
      if (a.date != null && b.date != null) {
        return a.date!.compareTo(b.date!);
      }
      return 0;
    });

    // Check if all readings share the same reference range
    bool hasCommonRef = false;
    String? commonRef;
    if (readings.isNotEmpty) {
      final firstRef = readings.first.formattedRefRange;
      if (firstRef != null && firstRef.isNotEmpty) {
        final allSame = readings.every((r) => r.formattedRefRange == firstRef);
        if (allSame) {
          hasCommonRef = true;
          commonRef = firstRef;
        }
      }
    }

    // Group test name and title
    String testTitle = 'Lab Result History';
    String? unit;
    if (msg.trend != null && msg.trend!.testName.isNotEmpty) {
      testTitle = '${msg.trend!.testName} History';
      unit = msg.trend!.unit;
    } else if (readings.isNotEmpty) {
      testTitle = '${readings.first.testName} History';
      unit = readings.first.unit;
    }

    // Deterministic Trend Calculation
    TrendInsightModel? trendModel;
    if (readings.length >= 2) {
      trendModel = _computeDeterministicTrend(
        readings: readings,
        fallbackTrend: msg.trend,
        testName: testTitle.replaceFirst(RegExp(r'\s+History$'), ''),
        unit: unit,
      );
    }

    // Generate calculation details text for transparency accordion
    String? calcDetails;
    if (trendModel != null) {
      final sign = trendModel.delta >= 0 ? '+' : '';
      final unitStr = trendModel.unit != null ? ' ${trendModel.unit}' : '';
      calcDetails =
          'Computed deterministically in Dart from verified report observations:\n'
          '• Comparison period: ${trendModel.comparisonPeriod}\n'
          '• Formula: Latest (${LabReadingModel._formatNum(trendModel.latestValue)}$unitStr) '
          '− Previous (${LabReadingModel._formatNum(trendModel.previousValue)}$unitStr) '
          '= $sign${LabReadingModel._formatNum(trendModel.delta)}$unitStr'
          '${trendModel.percentChange != null ? " ($sign${trendModel.percentChange!.toStringAsFixed(1)}%)" : ""}.\n'
          'Zero LLM arithmetic. 100% on-device precision.';
    }

    // Clean summary text by stripping duplicated verbatim observation lines and duplicated trend lines
    final cleanSummary = _cleanNarrativeSummary(msg.content);

    final labSection = LabTrendSectionModel(
      title: testTitle,
      unit: unit,
      hasCommonReferenceRange: hasCommonRef,
      commonReferenceRange: commonRef,
      readings: readings,
      trend: trendModel,
    );

    return StructuredHealthResponse(
      summary: cleanSummary.isNotEmpty ? cleanSummary : null,
      labSections: [labSection],
      sources: sources,
      disclaimer:
          'These results are an objective summary of your uploaded lab reports. Discuss them with your healthcare provider to understand their significance for your care.',
      calculationDetails: calcDetails,
      isDeflected: msg.isDeflected,
      isConversational: false,
      rawText: msg.content,
    );
  }

  /// Extracts clean narrative text, stripping verbatim bullet lines, raw trend math, and redundant notes
  static String _cleanNarrativeSummary(String raw) {
    final lines = raw.split('\n');
    final preserved = <String>[];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      // Skip lines that duplicate the structured elements
      if (trimmed.startsWith('•') ||
          trimmed.startsWith('-') ||
          trimmed.startsWith('*')) {
        // Skip verbatim observation bullets
        if (RegExp(r'\d+(?:\.\d+)?\s*(?:mg\/dL|%|mIU\/L|g\/dL|mmol\/L)').hasMatch(trimmed) &&
            (trimmed.contains('[Ref:') || trimmed.contains('[Printed Range:') || trimmed.contains('('))) {
          continue;
        }
      }

      if (trimmed.toLowerCase().startsWith('trend summary:') ||
          trimmed.toLowerCase().startsWith('calculated change') ||
          trimmed.toLowerCase().startsWith('overall, your levels') ||
          trimmed.toLowerCase().startsWith('verbatim records from') ||
          trimmed.toLowerCase().startsWith('observational records in')) {
        continue;
      }

      if (trimmed.toLowerCase().startsWith('note:') &&
          trimmed.toLowerCase().contains('healthcare provider')) {
        continue;
      }

      preserved.add(trimmed);
    }

    return preserved.join('\n\n').trim();
  }

  static TrendInsightModel? _computeDeterministicTrend({
    required List<LabReadingModel> readings,
    ChatTrendSummary? fallbackTrend,
    required String testName,
    String? unit,
  }) {
    final validReadings = readings
        .where((r) => r.valueNumeric != null)
        .toList();

    if (validReadings.length < 2) {
      if (fallbackTrend != null &&
          fallbackTrend.deltaFromPrevious != null &&
          readings.isNotEmpty) {
        // Graceful fallback from ChatTrendSummary
        final latest = readings.last.valueNumeric ?? 0.0;
        final delta = fallbackTrend.deltaFromPrevious!;
        final previous = latest - delta;
        return TrendInsightModel(
          comparisonPeriod: 'Between latest readings',
          testName: fallbackTrend.testName.isNotEmpty ? fallbackTrend.testName : testName,
          unit: fallbackTrend.unit ?? unit,
          delta: delta,
          percentChange: fallbackTrend.percentChangeFromPrevious,
          previousValue: previous,
          latestValue: latest,
          totalReadings: readings.length,
        );
      }
      return null;
    }

    final latest = validReadings.last;
    final previous = validReadings[validReadings.length - 2];
    final earliest = validReadings.first;

    final latestVal = latest.valueNumeric!;
    final previousVal = previous.valueNumeric!;
    final earliestVal = earliest.valueNumeric!;

    final delta = latestVal - previousVal;
    double? pctChange;
    if (previousVal != 0) {
      pctChange = (delta / previousVal) * 100.0;
    }

    double? overallDelta;
    double? overallPct;
    if (validReadings.length >= 3) {
      overallDelta = latestVal - earliestVal;
      if (earliestVal != 0) {
        overallPct = (overallDelta / earliestVal) * 100.0;
      }
    }

    String periodLabel = 'Between latest readings';
    if (previous.date != null && latest.date != null) {
      final pDate = DateFormat('MMM y').format(previous.date!);
      final lDate = DateFormat('MMM y').format(latest.date!);
      periodLabel = 'Between latest readings ($pDate → $lDate)';
    }

    return TrendInsightModel(
      comparisonPeriod: periodLabel,
      testName: testName,
      unit: unit ?? latest.unit,
      delta: delta,
      percentChange: pctChange,
      previousValue: previousVal,
      latestValue: latestVal,
      previousDate: previous.date,
      latestDate: latest.date,
      overallDelta: overallDelta,
      overallPercentChange: overallPct,
      earliestValue: earliestVal,
      earliestDate: earliest.date,
      totalReadings: validReadings.length,
    );
  }

  static LabReadingModel _parseReadingFromFact(
    CitedFact fact, {
    required int sourceIndex,
    AppDatabase? db,
    int? profileId,
  }) {
    // 1. If db is provided and observationId is valid, query DB directly
    // Only look up rows of the profile the message belongs to.
    if (db != null && profileId != null && fact.observationId.isNotEmpty) {
      try {
        final obs = _queryObservation(db, fact.observationId, profileId);
        if (obs != null) {
          final doc = db.getDocumentById(obs.docId, profileId: profileId);
          return LabReadingModel(
            testName: obs.rawTestName,
            valueNumeric: obs.valueNumeric,
            valueText: obs.valueText,
            unit: obs.unit,
            date: DateTime.fromMillisecondsSinceEpoch(obs.observedAt),
            labName: doc?.providerName ?? 'Diagnostic Report',
            refLow: obs.refRangeLow,
            refHigh: obs.refRangeHigh,
            refRangeRaw: obs.refRangeRaw,
            status: _statusFromFlag(obs.abnormalFlag),
            sourceIndex: sourceIndex,
            documentId: obs.docId,
            pageNum: obs.pageNum,
            boundingBox: obs.boundingBox,
            observationId: obs.id,
          );
        }
      } catch (_) {}
    }

    // 2. Parse from statement text
    final stmt = fact.statement;
    return _parseReadingFromStatement(stmt, fact, sourceIndex);
  }

  static ObservationEntry? _queryObservation(
    AppDatabase db,
    String obsId,
    int profileId,
  ) {
    try {
      return db.getObservationById(obsId, profileId: profileId);
    } catch (_) {
      return null;
    }
  }

  static LabReadingModel _parseReadingFromStatement(
    String stmt,
    CitedFact fact,
    int sourceIndex,
  ) {
    String testName = 'Lab Test';
    String valueText = '';
    double? valueNumeric;
    String? unit;
    DateTime? date;
    String? labName;
    String? refRange;
    LabStatus status = LabStatus.unknown;

    // Extract provider/lab name: e.g. (Apollo Diagnostics) or (SRL)
    final providerMatch = RegExp(r'\(([^)]+)\)$').firstMatch(stmt.trim());
    if (providerMatch != null) {
      final candidate = providerMatch.group(1)!.trim();
      if (!candidate.toUpperCase().contains('HIGH') &&
          !candidate.toUpperCase().contains('LOW')) {
        labName = candidate;
      }
    }

    // Extract date: YYYY-MM-DD
    final dateMatch = RegExp(r'\b(\d{4}-\d{2}-\d{2})\b').firstMatch(stmt);
    if (dateMatch != null) {
      date = DateTime.tryParse(dateMatch.group(1)!);
    }

    // Extract reference range: [Ref: ...] or [Printed Range: ...]
    final refMatch = RegExp(r'\[(?:Ref|Printed Range):\s*([^\]]+)\]', caseSensitive: false)
        .firstMatch(stmt);
    if (refMatch != null) {
      refRange = refMatch.group(1)!.trim();
    }

    // Extract status flag: (HIGH), (LOW), (ABNORMAL)
    final flagMatch = RegExp(r'\b(?:HIGH|LOW|ABNORMAL)\b', caseSensitive: false).firstMatch(stmt);
    if (flagMatch != null) {
      final f = flagMatch.group(0)!.toUpperCase();
      if (f == 'HIGH') {
        status = LabStatus.aboveRange;
      } else if (f == 'LOW') {
        status = LabStatus.belowRange;
      } else {
        status = LabStatus.outOfRange;
      }
    }

    // Extract value and unit: e.g. 95 mg/dL, 6.8%, 110 mg/dL
    final valueMatch = RegExp(
      r'([+-]?\d+(?:\.\d+)?)\s*(mg\/dL|mIU\/L|g\/dL|mmol\/L|mcg\/dL|pg\/mL|ng\/mL|cells\/mcL|%|fL|\/uL)?',
      caseSensitive: false,
    ).firstMatch(stmt);

    if (valueMatch != null) {
      valueText = valueMatch.group(1)!;
      valueNumeric = double.tryParse(valueText);
      unit = valueMatch.group(2);
    }

    // Extract test name (before colon or before "was" or before value)
    if (stmt.contains(':')) {
      testName = stmt.split(':')[0].replaceAll(RegExp(r'^[•\-\*]\s*'), '').trim();
    } else if (stmt.contains(' was ')) {
      testName = stmt.split(' was ')[0].replaceAll(RegExp(r'^[•\-\*]\s*'), '').trim();
    } else if (valueMatch != null && valueMatch.start > 0) {
      final prefix = stmt.substring(0, valueMatch.start).replaceAll(RegExp(r'^[•\-\*]\s*'), '').trim();
      if (prefix.isNotEmpty) {
        testName = prefix;
      }
    }

    // Parse ref range min/max if present
    double? rLow;
    double? rHigh;
    if (refRange != null) {
      final rangeNumbers = RegExp(r'(\d+(?:\.\d+)?)')
          .allMatches(refRange)
          .map((m) => double.tryParse(m.group(1)!))
          .whereType<double>()
          .toList();
      if (rangeNumbers.length >= 2) {
        rLow = rangeNumbers[0];
        rHigh = rangeNumbers[1];
      } else if (rangeNumbers.length == 1) {
        if (refRange.contains('<')) {
          rHigh = rangeNumbers[0];
        } else if (refRange.contains('>')) {
          rLow = rangeNumbers[0];
        }
      }
    }

    // Infer status if not flagged explicitly
    if (status == LabStatus.unknown && valueNumeric != null) {
      if (rLow != null && valueNumeric < rLow) {
        status = LabStatus.belowRange;
      } else if (rHigh != null && valueNumeric > rHigh) {
        status = LabStatus.aboveRange;
      } else if (rLow != null && rHigh != null) {
        status = LabStatus.normal;
      }
    }

    return LabReadingModel(
      testName: testName,
      valueNumeric: valueNumeric,
      valueText: valueText.isNotEmpty ? valueText : (valueNumeric?.toString() ?? ''),
      unit: unit,
      date: date,
      labName: labName ?? 'Diagnostic Lab',
      refLow: rLow,
      refHigh: rHigh,
      refRangeRaw: refRange,
      status: status,
      sourceIndex: sourceIndex,
      documentId: fact.documentId,
      pageNum: fact.pageNum,
      boundingBox: fact.boundingBox,
      observationId: fact.observationId,
    );
  }

  static LabStatus _statusFromFlag(AbnormalFlag flag) {
    switch (flag) {
      case AbnormalFlag.high:
        return LabStatus.aboveRange;
      case AbnormalFlag.low:
        return LabStatus.belowRange;
      case AbnormalFlag.abnormal:
        return LabStatus.outOfRange;
      case AbnormalFlag.normal:
        return LabStatus.normal;
      case AbnormalFlag.unknown:
        return LabStatus.unknown;
    }
  }

  static List<SourceCitationModel> _buildSourcesFromCitations(
    List<CitedFact> citations,
  ) {
    final list = <SourceCitationModel>[];
    for (int i = 0; i < citations.length; i++) {
      final fact = citations[i];
      String lab = 'Laboratory Report';
      DateTime? dt;

      final pMatch = RegExp(r'\(([^)]+)\)$').firstMatch(fact.statement.trim());
      if (pMatch != null) {
        final c = pMatch.group(1)!.trim();
        if (!c.toUpperCase().contains('HIGH') && !c.toUpperCase().contains('LOW')) {
          lab = c;
        }
      }

      final dMatch = RegExp(r'\b(\d{4}-\d{2}-\d{2})\b').firstMatch(fact.statement);
      if (dMatch != null) {
        dt = DateTime.tryParse(dMatch.group(1)!);
      }

      list.add(
        SourceCitationModel(
          index: i + 1,
          labName: lab,
          date: dt,
          pageNum: fact.pageNum,
          documentId: fact.documentId,
          boundingBox: fact.boundingBox,
          observationId: fact.observationId,
        ),
      );
    }
    return list;
  }
}
