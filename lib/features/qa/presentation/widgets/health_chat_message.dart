import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/ai/ai_engine_types.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/models/chat_message_entry.dart';
import '../../../../shared/widgets/paper_card.dart';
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: PaperCard(
        padding: const EdgeInsets.all(16),
        borderRadius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Bar: Model Attribution Badge & Timestamp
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
                          onPaper: true,
                        ),
                      ),
                      if (isStreaming) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0x1A155E9F),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0x4D155E9F)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 6,
                                height: 6,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: AppColors.accent,
                                ),
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Writing…',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontMono,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.accent,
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
                  style: const TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 8.5,
                    color: Color(0xFF334E68),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Deflection alert if applicable
            if (message.isDeflected || structured.isDeflected) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0x1FD3A21C),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x38D3A21C)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, size: 14, color: Color(0xFF855D00)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'SAFETY BOUNDARY · OBSERVATIONAL ONLY',
                        style: TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF855D00),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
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
              OutlinedButton.icon(
                onPressed: onCloudEscalate,
                icon: const Icon(Icons.cloud_outlined, size: 13),
                label: const Text('Go deeper with Cloud AI · asks first'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF5A448C),
                  side: const BorderSide(color: Color(0x385A448C)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  textStyle: const TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 6),

            // Concise Medical Disclaimer Card
            MedicalDisclaimerCard(text: structured.disclaimer),
          ],
        ),
      ),
    );
  }
}
