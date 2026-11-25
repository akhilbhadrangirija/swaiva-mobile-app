import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/ai/ai_engine_types.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/models/chat_message_entry.dart';
import '../../domain/models/structured_health_response.dart';
import 'calculation_details_card.dart';
import 'formatted_chat_response.dart';
import 'lab_trend_section.dart';
import 'medical_disclaimer_card.dart';
import 'model_attribution_badge.dart';
import 'source_citation_section.dart';
import 'trend_insight_card.dart';

/// Clinical-grade presentation widget for assistant responses in Swaiva Health Q&A.
/// Eliminates redundant reference ranges, duplicated trend calculations, and
/// overly verbose citations while providing a structured, trustworthy health report look.
class HealthChatMessage extends StatelessWidget {
  final ChatMessageEntry message;
  final AiInferenceEngine? fallbackEngine;
  final AppDatabase? database;

  /// Profile the message belongs to; required for DB lookups of citations.
  final int? profileId;
  final ValueChanged<SourceCitationModel>? onSourceTap;
  final VoidCallback? onCloudEscalate;
  final bool isStreaming;

  const HealthChatMessage({
    super.key,
    required this.message,
    this.fallbackEngine,
    this.database,
    this.profileId,
    this.onSourceTap,
    this.onCloudEscalate,
    this.isStreaming = false,
  });

  @override
  Widget build(BuildContext context) {
    final engine = message.engine ?? fallbackEngine ?? AiInferenceEngine.deterministicEngine;
    final timeStr = DateFormat('hh:mm a').format(
      DateTime.fromMillisecondsSinceEpoch(message.createdAt),
    );

    // Parse structured health response
    final structured = StructuredHealthResponse.fromMessage(
      message,
      db: database,
      profileId: profileId,
    );

    final c = context.sw;
    final tail = Radius.circular(c.isLight ? 6 : 4);
    final round = Radius.circular(c.isLight ? 22 : 18);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Who wrote it, "Writing…" while streaming, and the time
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ModelAttributionBadge(
                      engine: engine,
                      latencyMs: message.latencyMs,
                    ),
                  ),
                  if (isStreaming) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.citeBg,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 8,
                            height: 8,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: c.citeFg,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Writing…',
                            style: TextStyle(
                              fontFamily: AppTypography.fontMono,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: c.citeFg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              timeStr,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 11,
                color: c.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),

        // Deflection alert if applicable
        if (message.isDeflected || structured.isDeflected) ...[
          // `.warnbox`
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: c.warnBg,
              borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
              border: c.isLight ? null : Border.all(color: c.warnBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.shield_outlined, size: 14, color: c.warnFg),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SAFETY BOUNDARY · OBSERVATIONAL ONLY',
                    style: AppTypography.badge.copyWith(color: c.warnFg),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
        ],

        // Narrative Message Summary
        if (structured.summary != null && structured.summary!.isNotEmpty) ...[
          FormattedChatResponse(
            text: isStreaming ? '${structured.summary!} ▍' : structured.summary!,
            onSourceLinkTap: (n) {
              for (final source in structured.sources) {
                if (source.index == n) {
                  onSourceTap?.call(source);
                  return;
                }
              }
            },
          ),
          const SizedBox(height: 6),
        ] else if (message.content.isNotEmpty) ...[
          FormattedChatResponse(
            text: isStreaming ? '${message.content} ▍' : message.content,
          ),
          const SizedBox(height: 6),
        ],

        // Reusable Lab Trend Section(s)
        if (structured.hasLabResults) ...[
          for (final section in structured.labSections) ...[
            LabTrendSection(
              section: section,
              onSourceTap: onSourceTap,
            ),
            // Trend Insight Card (Consolidated, shown once if trend exists)
            if (section.trend != null)
              TrendInsightCard(trend: section.trend!),
          ],
        ] else if (message.trend != null) ...[
          // Fallback Trend Card if no section was parsed
          TrendInsightCard(
            trend: TrendInsightModel(
              comparisonPeriod: 'Trend from previous reading',
              testName: message.trend!.testName,
              unit: message.trend!.unit,
              delta: message.trend!.deltaFromPrevious ?? 0.0,
              percentChange: message.trend!.percentChangeFromPrevious,
              previousValue: 0.0,
              latestValue: message.trend!.deltaFromPrevious ?? 0.0,
              totalReadings: 2,
            ),
          ),
        ],

        // Optional Expandable "How was this calculated?"
        if (structured.calculationDetails != null && structured.hasTrend)
          CalculationDetailsCard(details: structured.calculationDetails!),

        // Source Citations Section (Compact & Expandable)
        if (structured.hasSources) ...[
          SourceCitationSection(
            sources: structured.sources,
            onSourceTap: onSourceTap,
          ),
        ] else if (message.citations.isNotEmpty) ...[
          SourceCitationSection(
            sources: [
              for (int i = 0; i < message.citations.length; i++)
                SourceCitationModel(
                  index: i + 1,
                  labName: 'Lab Report',
                  pageNum: message.citations[i].pageNum,
                  documentId: message.citations[i].documentId,
                  boundingBox: message.citations[i].boundingBox,
                  observationId: message.citations[i].observationId,
                ),
            ],
            onSourceTap: onSourceTap,
          ),
        ],

        // Cloud AI Escalation button
        if (engine != AiInferenceEngine.cloudRelayGeminiFlash &&
            !message.isDeflected &&
            onCloudEscalate != null) ...[
          const SizedBox(height: 8),
          // Cloud tone, like `.sent`.
          Material(
            color: c.cloudBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
              side: c.isLight
                  ? BorderSide.none
                  : BorderSide(color: c.cloudBorder),
            ),
            child: InkWell(
              onTap: onCloudEscalate,
              borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cloud_outlined, size: 14, color: c.cloudFg),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          'Go deeper with Cloud AI · asks first',
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: c.cloudFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],

        // Concise Medical Disclaimer Card
        MedicalDisclaimerCard(text: structured.disclaimer),
      ],
    );

    // `.msg-a`: a surface card on dark, a filled card on light, with the
    // corner nearest the conversation's left edge tucked in.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: 0.94,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.answerBg,
              borderRadius: BorderRadius.only(
                topLeft: tail,
                topRight: round,
                bottomLeft: round,
                bottomRight: round,
              ),
              border: c.isLight ? null : Border.all(color: c.answerBorder),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: c.answerText),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
