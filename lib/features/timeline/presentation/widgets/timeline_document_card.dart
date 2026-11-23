import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/database/models/document_entry.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/swaiva_badge.dart';

/// Memory Record Card matching `.memory-record` from the Swaiva HTML reference.
/// Features a dedicated date column, glowing timeline connector, and interactive card.
class TimelineDocumentCard extends StatelessWidget {
  final DocumentEntry document;
  final List<ObservationEntry> observations;
  final VoidCallback? onTap;
  final void Function(ObservationEntry observation)? onObservationTap;
  final VoidCallback? onExtractTap;
  final VoidCallback? onDeleteTap;
  final bool isLastInGroup;

  const TimelineDocumentCard({
    super.key,
    required this.document,
    this.observations = const [],
    this.onTap,
    this.onObservationTap,
    this.onExtractTap,
    this.onDeleteTap,
    this.isLastInGroup = false,
  });

  @override
  Widget build(BuildContext context) {
    final reportDate = document.reportDate != null
        ? DateTime.fromMillisecondsSinceEpoch(document.reportDate!)
        : DateTime.fromMillisecondsSinceEpoch(document.importedAt);
    final dayStr = DateFormat('dd').format(reportDate);
    final monthStr = DateFormat('MMM').format(reportDate).toUpperCase();

    final isRx = document.docType == DocType.prescription;
    final isLab = document.docType == DocType.labReport;

    final abnormalObs = observations
        .where(
          (o) =>
              o.abnormalFlag == AbnormalFlag.high ||
              o.abnormalFlag == AbnormalFlag.low ||
              o.abnormalFlag == AbnormalFlag.abnormal,
        )
        .toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Date Column (42px)
            SizedBox(
              width: 42,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  children: [
                    Text(
                      dayStr,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: AppColors.bright,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      monthStr,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 7.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Timeline Line & Glowing Node (15px)
            SizedBox(
              width: 15,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  // Connecting vertical line
                  Positioned(
                    top: 26,
                    bottom: isLastInGroup ? 20 : -10,
                    child: Container(
                      width: 1,
                      color: const Color(0x336FB1FF), // rgba(111, 177, 255, 0.2)
                    ),
                  ),
                  // Glowing Node
                  Positioned(
                    top: 20,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.electric,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.electric,
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),

            // 3. Memory Card
            Expanded(
              child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                constraints: const BoxConstraints(minHeight: 72),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: AppColors.surfaceGlass,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderCard, width: 1),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Document Icon in rounded box
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isRx
                            ? const Color(0x38B6A2FF) // violet tint
                            : const Color(0x336FB1FF), // blue tint
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Center(
                        child: Icon(
                          isRx
                              ? Icons.medication_outlined
                              : isLab
                              ? Icons.science_outlined
                              : Icons.description_outlined,
                          size: 16,
                          color: isRx
                              ? const Color(0xFFB6A2FF)
                              : AppColors.blue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Copy & Chips
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            document.title,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.bright,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${document.providerName ?? "Provider not stated"} · ${document.pageCount} page${document.pageCount > 1 ? "s" : ""}',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Badges Row
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              // Doc Type
                              SwaivaBadge(
                                text: _formatDocType(document.docType),
                                type: BadgeType.blue,
                              ),

                              // Observation count or Extract Facts button
                              if (observations.isNotEmpty)
                                SwaivaBadge(
                                  text: '${observations.length} VALUES',
                                  type: BadgeType.neutral,
                                )
                              else
                                InkWell(
                                  onTap: onExtractTap,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0x266FB1FF),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AppColors.electric,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.auto_awesome,
                                          size: 10,
                                          color: AppColors.electric,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'EXTRACT FACTS',
                                          style: TextStyle(
                                            fontFamily: AppTypography.fontMono,
                                            fontSize: 8,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.electric,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                              // Abnormal observation badges
                              ...abnormalObs.take(2).map((obs) {
                                final isHigh =
                                    obs.abnormalFlag == AbnormalFlag.high;
                                return InkWell(
                                  onTap: onObservationTap != null
                                      ? () => onObservationTap!(obs)
                                      : null,
                                  child: SwaivaBadge(
                                    text:
                                        '${isHigh ? "▲" : "▼"} ${obs.canonicalCode} ${obs.valueText}',
                                    type: isHigh
                                        ? BadgeType.high
                                        : BadgeType.low,
                                  ),
                                );
                              }),

                              // Needs Review Badge
                              if (document.processingStatus ==
                                  ProcessingStatus.needsReview)
                                const SwaivaBadge(
                                  text: 'NEEDS REVIEW',
                                  type: BadgeType.review,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Trailing Status or Actions
                    PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.more_vert,
                        size: 16,
                        color: AppColors.muted,
                      ),
                      padding: EdgeInsets.zero,
                      color: AppColors.soft,
                      onSelected: (action) {
                        if (action == 'extract') onExtractTap?.call();
                        if (action == 'delete') onDeleteTap?.call();
                      },
                      itemBuilder: (context) => [
                        if (observations.isEmpty)
                          const PopupMenuItem(
                            value: 'extract',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome,
                                  size: 16,
                                  color: AppColors.blue,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Extract Facts',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: AppColors.high,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Delete Document',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.high,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  String _formatDocType(DocType type) {
    switch (type) {
      case DocType.labReport:
        return 'LAB REPORT';
      case DocType.prescription:
        return 'PRESCRIPTION';
      case DocType.dischargeSummary:
        return 'DISCHARGE';
      case DocType.imaging:
        return 'IMAGING';
      case DocType.other:
        return 'CLINICAL NOTE';
    }
  }
}
