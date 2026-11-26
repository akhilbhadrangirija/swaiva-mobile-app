import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/database/models/document_entry.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/sw_cards.dart';
import '../../../../shared/widgets/sw_components.dart';

/// One card holding up to [limit] record rows: icon chip by type, title,
/// "lab · date" and a status badge. Used by Home (Recent) and Records.
class RecentRecordsCard extends StatelessWidget {
  final List<DocumentEntry> documents;
  final Map<String, List<ObservationEntry>> observationsByDoc;
  final int limit;
  const RecentRecordsCard({
    super.key,
    required this.documents,
    required this.observationsByDoc,
    this.limit = 3,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final rows = documents.take(limit).toList();
    return SwCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
            _row(context, rows[i], observationsByDoc[rows[i].id] ?? const []),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    DocumentEntry doc,
    List<ObservationEntry> observations,
  ) {
    final c = context.sw;
    final date = DateTime.fromMillisecondsSinceEpoch(
      doc.reportDate ?? doc.importedAt,
    );
    final isRx = doc.docType == DocType.prescription;
    final isLab = doc.docType == DocType.labReport;
    final high = observations
        .where((o) => o.abnormalFlag == AbnormalFlag.high)
        .length;
    final low = observations
        .where((o) => o.abnormalFlag == AbnormalFlag.low)
        .length;

    final Widget? chip;
    if (doc.processingStatus == ProcessingStatus.needsReview) {
      chip = const SwStatusChip('Review', tone: SwTone.review);
    } else if (isRx) {
      chip = const SwStatusChip('Rx', tone: SwTone.info);
    } else if (high > 0) {
      chip = SwStatusChip('$high high', tone: SwTone.high);
    } else if (low > 0) {
      chip = SwStatusChip('$low low', tone: SwTone.low);
    } else if (observations.isNotEmpty) {
      chip = const SwStatusChip('In range', tone: SwTone.ok);
    } else {
      chip = null;
    }

    final provider = doc.providerName?.trim() ?? '';
    final dateText = DateFormat('d MMM yyyy').format(date);
    final meta = provider.isEmpty ? dateText : '$provider · $dateText';
    // Titles often start with the lab ("Riverside Clinical Lab · Diabetes
    // screening"); the meta line already names it, so show the rest.
    var title = doc.title;
    if (provider.isNotEmpty) {
      for (final sep in [' · ', ' - ', ' – ', ': ']) {
        final prefix = '$provider$sep';
        if (title.length > prefix.length &&
            title.toLowerCase().startsWith(prefix.toLowerCase())) {
          title = title.substring(prefix.length).trim();
          break;
        }
      }
    }
    return InkWell(
      onTap: () => context.push(
        '/provenance-viewer',
        extra: {'documentId': doc.id, 'initialPage': 1},
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            IconChip(
              isRx
                  ? Icons.medication_outlined
                  : isLab
                  ? Icons.science_outlined
                  : Icons.description_outlined,
              tone: isRx
                  ? IconChipTone.violet
                  : isLab
                  ? IconChipTone.blue
                  : IconChipTone.sky,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle.copyWith(color: c.text),
                  ),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardSub.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
            if (chip != null) ...[const SizedBox(width: 8), chip],
          ],
        ),
      ),
    );
  }
}
