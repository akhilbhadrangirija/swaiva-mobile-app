import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/database/models/document_entry.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/sw_components.dart';
import '../../../../shared/widgets/sw_cards.dart';

/// Timeline card: icon chip, title, date, and one row of status chips.
class TimelineDocumentCard extends StatelessWidget {
  final DocumentEntry document;
  final List<ObservationEntry> observations;
  final VoidCallback? onTap;
  final void Function(ObservationEntry observation)? onObservationTap;
  final VoidCallback? onExtractTap;
  final VoidCallback? onDeleteTap;

  const TimelineDocumentCard({
    super.key,
    required this.document,
    this.observations = const [],
    this.onTap,
    this.onObservationTap,
    this.onExtractTap,
    this.onDeleteTap,
  });

  @override
  Widget build(BuildContext context) {
    final reportDate = document.reportDate != null
        ? DateTime.fromMillisecondsSinceEpoch(document.reportDate!)
        : DateTime.fromMillisecondsSinceEpoch(document.importedAt);
    final isRx = document.docType == DocType.prescription;
    final isLab = document.docType == DocType.labReport;
    final isVisit = document.docType == DocType.dischargeSummary;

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
      fontSize: 14,
      color: c.text,
    );

    final isReview = document.processingStatus == ProcessingStatus.needsReview;
    final pages = document.pageCount > 1
        ? ' · ${document.pageCount} pages'
        : '';
    final date = DateFormat('d MMM').format(reportDate);
    final provider = (document.providerName ?? '').trim();
    final shownProvider = document.title.contains(provider) ? '' : provider;
    final meta = '$shownProvider$pages'.replaceFirst(RegExp(r'^ · '), '');
    final count = observations.length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SwTile(
        onTap: onTap,
        radius: c.radiusTile,
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: IconChip(
                isRx
                    ? Icons.medication_outlined
                    : isLab
                    ? Icons.science_outlined
                    : Icons.description_outlined,
                tone: isRx
                    ? IconChipTone.violet
                    : isVisit
                    ? IconChipTone.sky
                    : IconChipTone.blue,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: Text(
                            document.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          date,
                          style: AppTypography.cardSub.copyWith(
                            color: c.textMuted,
                          ),
                        ),
                      ],
                    ),
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.cardSub.copyWith(
                          color: c.textMuted,
                        ),
                      ),
                    ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (isVisit && count == 0)
                            const SwStatusChip('Visit')
                          else if (count > 0)
                            SwStatusChip(
                              count == 1 ? '1 value' : '$count values',
                            ),
                          // Out-of-range values, named by rawTestName
                          ...abnormalObs.take(2).map((obs) {
                            final isHigh =
                                obs.abnormalFlag == AbnormalFlag.high;
                            return InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: onObservationTap != null
                                  ? () => onObservationTap!(obs)
                                  : null,
                              child: SwStatusChip(
                                '${isHigh ? "▲" : "▼"} ${obs.rawTestName} ${obs.valueText}',
                                tone: isHigh ? SwTone.high : SwTone.low,
                              ),
                            );
                          }),
                          if (isReview)
                            const SwStatusChip('Review', tone: SwTone.review),
                          if (observations.isEmpty)
                            InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: onExtractTap,
                              child: const SwStatusChip(
                                'Read results',
                                icon: Icons.auto_awesome,
                                tone: SwTone.info,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Document actions',
              icon: Icon(Icons.more_vert, size: 18, color: c.textMuted),
              padding: EdgeInsets.zero,
              color: c.sheet,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: c.isLight ? BorderSide.none : BorderSide(color: c.line),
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
                        Icon(Icons.auto_awesome, size: 16, color: c.link),
                        const SizedBox(width: 8),
                        Text(
                          'Read results',
                          style: TextStyle(fontSize: 13, color: c.text),
                        ),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, size: 16, color: c.dangerFg),
                      const SizedBox(width: 8),
                      Text(
                        'Delete',
                        style: TextStyle(fontSize: 13, color: c.dangerFg),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
