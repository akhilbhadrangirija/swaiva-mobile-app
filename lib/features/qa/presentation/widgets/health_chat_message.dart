import 'package:flutter/material.dart';

import '../../../../app/config/app_constants.dart';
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

/// One answer card: the answer text with [n] source pills, compact readings
/// and a delta chip, one collapsed "Details" expander (calculation working
/// and sources) and a quiet footer with the engine and the disclaimer button.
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
    final engine =
        message.engine ??
        fallbackEngine ??
        AiInferenceEngine.deterministicEngine;

    final structured = StructuredHealthResponse.fromMessage(
      message,
      db: database,
      profileId: profileId,
    );

    final c = context.sw;
    const tail = Radius.circular(4);
    const round = Radius.circular(12);

    final sources = structured.hasSources
        ? structured.sources
        : [
            for (int i = 0; i < message.citations.length; i++)
              SourceCitationModel(
                index: i + 1,
                labName: 'Lab Report',
                pageNum: message.citations[i].pageNum,
                documentId: message.citations[i].documentId,
                boundingBox: message.citations[i].boundingBox,
                observationId: message.citations[i].observationId,
              ),
          ];
    final calc = (structured.calculationDetails != null && structured.hasTrend)
        ? structured.calculationDetails!
        : null;
    final showDetails =
        (calc != null && calc.trim().isNotEmpty) || sources.isNotEmpty;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The writer chip: who wrote this and where it ran.
        Align(
          alignment: Alignment.centerLeft,
          child: ModelAttributionBadge(engine: engine, chip: true),
        ),
        const SizedBox(height: 10),
        // The safety marker stays visible, as a short chip.
        if (message.isDeflected || structured.isDeflected) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: c.warnBg,
                borderRadius: BorderRadius.circular(10),
                border: c.isLight ? null : Border.all(color: c.warnBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_outlined, size: 14, color: c.warnFg),
                  const SizedBox(width: 6),
                  Text(
                    'Not medical advice',
                    style: AppTypography.badge.copyWith(color: c.warnFg),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 9),
        ],

        // The answer text (unchanged), with [n] source pills
        if (structured.summary != null && structured.summary!.isNotEmpty)
          FormattedChatResponse(
            text: isStreaming
                ? '${structured.summary!} ▍'
                : structured.summary!,
            onSourceLinkTap: (n) {
              for (final source in structured.sources) {
                if (source.index == n) {
                  onSourceTap?.call(source);
                  return;
                }
              }
            },
          )
        else if (message.content.isNotEmpty)
          FormattedChatResponse(
            text: isStreaming ? '${message.content} ▍' : message.content,
          ),

        // Readings as compact rows, the change as one inline chip
        if (structured.hasLabResults) ...[
          for (final section in structured.labSections) ...[
            LabTrendSection(section: section, onSourceTap: onSourceTap),
            if (section.trend != null) TrendInsightCard(trend: section.trend!),
          ],
        ] else if (message.trend != null)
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

        // One collapsed expander: calculation working and sources
        if (showDetails)
          _DetailsExpander(
            children: [
              if (calc != null)
                CalculationDetailsCard(details: calc, embedded: true),
              if (sources.isNotEmpty)
                SourceCitationSection(
                  sources: sources,
                  onSourceTap: onSourceTap,
                  embedded: true,
                ),
            ],
          ),

        // Cloud AI Escalation button
        if (engine != AiInferenceEngine.cloudRelayGeminiFlash &&
            !message.isDeflected &&
            onCloudEscalate != null) ...[
          const SizedBox(height: 8),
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

        // Footer: the disclaimer, visible, ("Writing…" while streaming), ⓘ
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                structured.disclaimer.length <= 120
                    ? structured.disclaimer
                    : AppConstants.groundedQaDisclaimer,
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 12,
                  color: c.textMuted,
                ),
              ),
            ),
            if (isStreaming) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 9,
                height: 9,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: c.citeFg,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'Writing…',
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11,
                  color: c.citeFg,
                ),
              ),
            ],
            MedicalDisclaimerCard(text: structured.disclaimer),
          ],
        ),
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
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
            decoration: BoxDecoration(
              color: c.answerBg,
              borderRadius: const BorderRadius.only(
                topLeft: tail,
                topRight: round,
                bottomLeft: round,
                bottomRight: round,
              ),
              border: c.isLight ? null : Border.all(color: c.answerBorder),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: c.answerText),
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Details": collapsed by default; holds the calculation and the sources.
class _DetailsExpander extends StatefulWidget {
  final List<Widget> children;
  const _DetailsExpander({required this.children});

  @override
  State<_DetailsExpander> createState() => _DetailsExpanderState();
}

class _DetailsExpanderState extends State<_DetailsExpander> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const ValueKey('answer-details'),
          onTap: () => setState(() => _open = !_open),
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              children: [
                Text(
                  'Details',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: c.link,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  _open
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: c.link,
                ),
              ],
            ),
          ),
        ),
        if (_open)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            decoration: BoxDecoration(
              color: c.surfaceSub,
              borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
              border: c.cardBorder,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: widget.children,
            ),
          ),
      ],
    );
  }
}
