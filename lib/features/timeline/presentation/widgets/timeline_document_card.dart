import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/database/models/document_entry.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/sw_components.dart';
import '../../../../shared/widgets/swaiva_badge.dart';

/// Timeline row matching `.mrec` in the design: a date column, the dot-and-
/// line rail, and an `.mcard` with icon chip, title, provider and badges.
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

    final c = context.sw;
    final titleStyle = AppTypography.cardTitle.copyWith(
      fontSize: 13.5,
      color: c.text,
    );

    // `.mrec`: 42px date column, 15px rail, `.mcard`.
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // `.mdate`
            SizedBox(
              width: 42,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  children: [
                    Text(
                      dayStr,
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: c.text,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      monthStr,
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // `.mline`: dot and connecting rail
            SizedBox(
              width: 15,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  if (!isLastInGroup)
                    Positioned(
                      top: 30,
                      bottom: -18,
                      child: Container(
                        width: 1,
                        color: c.isLight
                            ? c.line
                            : c.link.withValues(alpha: 0.2),
                      ),
                    ),
                  Positioned(
                    top: c.isLight ? 19 : 22,
                    child: Container(
                      width: c.isLight ? 12 : 6,
                      height: c.isLight ? 12 : 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.isLight ? c.primary : c.link,
                        border: c.isLight
                            ? Border.all(color: c.highlight, width: 3)
                            : null,
                        boxShadow: c.isLight
                            ? null
                            : [BoxShadow(color: c.link, blurRadius: 10)],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // `.mcard`
            Expanded(
              child: SwTile(
                onTap: onTap,
                padding: const EdgeInsets.fromLTRB(13, 13, 4, 13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconChip(
                      isRx
                          ? Icons.medication_outlined
                          : isLab
                          ? Icons.science_outlined
                          : Icons.description_outlined,
                      tone: isRx ? IconChipTone.violet : IconChipTone.blue,
                      size: 34,
                      iconSize: 16,
                    ),
                    const SizedBox(width: 10),

                    // `.rcopy` and `.brow`
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            document.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${document.providerName ?? "Provider not stated"} · ${document.pageCount} page${document.pageCount > 1 ? "s" : ""}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 12,
                              color: c.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 5,
                            runSpacing: 5,
                            children: [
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
                                _ExtractChip(onTap: onExtractTap),

                              // Out-of-range values, named by rawTestName
                              ...abnormalObs.take(2).map((obs) {
                                final isHigh =
                                    obs.abnormalFlag == AbnormalFlag.high;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(7),
                                  onTap: onObservationTap != null
                                      ? () => onObservationTap!(obs)
                                      : null,
                                  child: SwaivaBadge(
                                    text:
                                        '${isHigh ? "▲" : "▼"} ${obs.rawTestName} ${obs.valueText}',
                                    type: isHigh
                                        ? BadgeType.high
                                        : BadgeType.low,
                                  ),
                                );
                              }),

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

                    // Actions
                    PopupMenuButton<String>(
                      tooltip: 'Document actions',
                      icon: Icon(
                        Icons.more_vert,
                        size: 18,
                        color: c.textMuted,
                      ),
                      padding: EdgeInsets.zero,
                      color: c.sheet,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: c.isLight
                            ? BorderSide.none
                            : BorderSide(color: c.line),
                      ),
                      onSelected: (action) {
                        if (action == 'extract') onExtractTap?.call();
                        if (action == 'delete') onDeleteTap?.call();
                      },
                      itemBuilder: (context) => [
                        if (observations.isEmpty)
                          PopupMenuItem(
                            value: 'extract',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome,
                                  size: 16,
                                  color: c.link,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Extract Facts',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: c.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: c.dangerFg,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Delete Document',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: c.dangerFg,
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

/// "Extract facts" action in the badge row, styled as an info badge.
class _ExtractChip extends StatelessWidget {
  final VoidCallback? onTap;
  const _ExtractChip({this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Material(
      color: c.infoBg,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome, size: 10, color: c.infoFg),
              const SizedBox(width: 4),
              Text(
                'EXTRACT FACTS',
                style: AppTypography.badge.copyWith(color: c.infoFg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
