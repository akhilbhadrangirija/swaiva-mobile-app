import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../shared/widgets/swaiva_badge.dart';
import '../../domain/models/structured_health_response.dart';

/// Compact reading rows: value, date, [n] source and a status chip.
class LabTrendSection extends StatelessWidget {
  final LabTrendSectionModel section;
  final ValueChanged<SourceCitationModel>? onSourceTap;

  const LabTrendSection({super.key, required this.section, this.onSourceTap});

  @override
  Widget build(BuildContext context) {
    if (section.readings.isEmpty) return const SizedBox.shrink();
    final c = context.sw;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4, bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: c.surfaceSub,
        borderRadius: BorderRadius.circular(c.isLight ? 18 : 14),
        border: c.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(c),
          for (var i = 0; i < section.readings.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.lineSoft),
            _buildReadingRow(c, section.readings[i]),
          ],
        ],
      ),
    );
  }

  /// Title, unit chip and, when every reading shares it, the printed range.
  /// Differing ranges show per row ("Ref: ...") instead of a note.
  Widget _buildHeader(SwaivaColors c) {
    final common = section.hasCommonReferenceRange
        ? section.commonReferenceRange
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.biotech_outlined, size: 16, color: c.textSoft),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(
                    color: c.text,
                    fontSize: 14,
                  ),
                ),
              ),
              if (section.unit != null && section.unit!.isNotEmpty)
                SwaivaBadge(text: section.unit!, type: BadgeType.neutral),
            ],
          ),
          if (common != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  'Reference range: ',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 11.5,
                    color: c.textMuted,
                  ),
                ),
                Flexible(
                  child: Text(
                    common,
                    style: TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: c.text,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReadingRow(SwaivaColors c, LabReadingModel reading) {
    return InkWell(
      onTap: () {
        onSourceTap?.call(
          SourceCitationModel(
            index: reading.sourceIndex,
            labName: reading.labName ?? 'Lab Report',
            date: reading.date,
            pageNum: reading.pageNum,
            documentId: reading.documentId,
            boundingBox: reading.boundingBox,
            observationId: reading.observationId,
          ),
        );
      },
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reading.formattedValue,
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.2,
                        color: c.title,
                      ),
                    ),
                    if (!section.hasCommonReferenceRange &&
                        reading.formattedRefRange != null)
                      Text(
                        'Ref: ${reading.formattedRefRange!}',
                        style: TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 11,
                          color: c.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  reading.formattedDate,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 12,
                    color: c.textSoft,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: c.citeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '[${reading.sourceIndex}]',
                  style: TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: c.citeFg,
                  ),
                ),
              ),
              SwaivaBadge(
                text: reading.status.label,
                type: _badgeType(reading.status),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static BadgeType _badgeType(LabStatus status) {
    switch (status) {
      case LabStatus.normal:
        return BadgeType.normal;
      case LabStatus.aboveRange:
        return BadgeType.high;
      case LabStatus.belowRange:
        return BadgeType.low;
      case LabStatus.outOfRange:
        return BadgeType.review;
      case LabStatus.unknown:
        return BadgeType.neutral;
    }
  }
}
