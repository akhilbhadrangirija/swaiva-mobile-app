import 'dart:convert';

import '../../../features/qa/domain/grounded_qa_service.dart';
import '../../../features/trends/domain/trend_calculator.dart';
import '../../ai/ai_engine_types.dart';

/// Lightweight summary of a calculated biomarker trend attached to a chat turn
class ChatTrendSummary {
  final String canonicalCode;
  final String testName;
  final String? unit;
  final double? deltaFromPrevious;
  final double? percentChangeFromPrevious;

  ChatTrendSummary({
    required this.canonicalCode,
    required this.testName,
    this.unit,
    this.deltaFromPrevious,
    this.percentChangeFromPrevious,
  });

  Map<String, dynamic> toMap() => {
        'canonical_code': canonicalCode,
        'test_name': testName,
        'unit': unit,
        'delta_from_previous': deltaFromPrevious,
        'percent_change_from_previous': percentChangeFromPrevious,
      };

  factory ChatTrendSummary.fromMap(Map<String, dynamic> map) =>
      ChatTrendSummary(
        canonicalCode: map['canonical_code'] as String? ?? '',
        testName: map['test_name'] as String? ?? '',
        unit: map['unit'] as String?,
        deltaFromPrevious: (map['delta_from_previous'] as num?)?.toDouble(),
        percentChangeFromPrevious:
            (map['percent_change_from_previous'] as num?)?.toDouble(),
      );

  factory ChatTrendSummary.fromBiomarkerTrend(BiomarkerTrendSummary t) =>
      ChatTrendSummary(
        canonicalCode: t.canonicalCode,
        testName: t.testName,
        unit: t.unit,
        deltaFromPrevious: t.deltaFromPrevious,
        percentChangeFromPrevious: t.percentChangeFromPrevious,
      );
}

/// Database model for a single chat turn in Swaiva's multi-turn conversational health Q&A.
class ChatMessageEntry {
  final String id;
  final String sessionId;
  final String role; // 'user' | 'assistant' | 'system'
  final String content;
  final AiInferenceEngine? engine;
  final List<CitedFact> citations;
  final ChatTrendSummary? trend;
  final int createdAt;
  final int? latencyMs;
  final bool isDeflected;

  ChatMessageEntry({
    required this.id,
    this.sessionId = 'default_session',
    required this.role,
    required this.content,
    this.engine,
    this.citations = const [],
    this.trend,
    required this.createdAt,
    this.latencyMs,
    this.isDeflected = false,
  });

  bool get isUser => role == 'user';
  bool get isAssistant => role == 'assistant';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'session_id': sessionId,
      'role': role,
      'content': content,
      'engine_type': engine?.name,
      'citations_json': citations.isNotEmpty
          ? jsonEncode(citations.map((c) => c.toMap()).toList())
          : null,
      'trend_json': trend != null ? jsonEncode(trend!.toMap()) : null,
      'created_at': createdAt,
      'latency_ms': latencyMs,
      'is_deflected': isDeflected ? 1 : 0,
    };
  }

  factory ChatMessageEntry.fromMap(Map<String, dynamic> map) {
    // Parse citations
    final citationsList = <CitedFact>[];
    final citationsRaw = map['citations_json'] as String?;
    if (citationsRaw != null && citationsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(citationsRaw) as List;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            citationsList.add(
              CitedFact(
                statement: item['statement'] as String? ?? '',
                observationId: item['observation_id'] as String? ?? '',
                documentId: item['document_id'] as String? ?? '',
                pageNum: item['page_num'] as int? ?? 1,
                boundingBox: (item['bounding_box'] as List?)
                        ?.map((e) => (e as num).toDouble())
                        .toList() ??
                    [0.0, 0.0, 1.0, 1.0],
              ),
            );
          }
        }
      } catch (_) {}
    }

    // Parse trend
    ChatTrendSummary? parsedTrend;
    final trendRaw = map['trend_json'] as String?;
    if (trendRaw != null && trendRaw.isNotEmpty) {
      try {
        final m = jsonDecode(trendRaw) as Map<String, dynamic>;
        parsedTrend = ChatTrendSummary.fromMap(m);
      } catch (_) {}
    }

    return ChatMessageEntry(
      id: map['id'] as String,
      sessionId: map['session_id'] as String? ?? 'default_session',
      role: map['role'] as String,
      content: map['content'] as String,
      engine: map['engine_type'] != null
          ? AiInferenceEngine.fromString(map['engine_type'] as String)
          : null,
      citations: citationsList,
      trend: parsedTrend,
      createdAt: map['created_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      latencyMs: map['latency_ms'] as int?,
      isDeflected: (map['is_deflected'] as int? ?? 0) == 1,
    );
  }

  ChatMessageEntry copyWith({
    String? id,
    String? sessionId,
    String? role,
    String? content,
    AiInferenceEngine? engine,
    List<CitedFact>? citations,
    ChatTrendSummary? trend,
    int? createdAt,
    int? latencyMs,
    bool? isDeflected,
  }) {
    return ChatMessageEntry(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      role: role ?? this.role,
      content: content ?? this.content,
      engine: engine ?? this.engine,
      citations: citations ?? this.citations,
      trend: trend ?? this.trend,
      createdAt: createdAt ?? this.createdAt,
      latencyMs: latencyMs ?? this.latencyMs,
      isDeflected: isDeflected ?? this.isDeflected,
    );
  }
}
