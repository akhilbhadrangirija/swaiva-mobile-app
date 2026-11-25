import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../shared/widgets/sw_components.dart';
import '../../../../shared/widgets/swaiva_badge.dart';
import '../../domain/models/structured_health_response.dart';

/// Reusable Lab Trend Section displaying longitudinal lab results in a clean,
/// clinical-grade table format. Reference ranges are displayed once when shared,
/// values are prominent, and status indicators are subtle.
class LabTrendSection extends StatelessWidget {
  final LabTrendSectionModel section;
  final ValueChanged<SourceCitationModel>? onSourceTap;

  const LabTrendSection({
    super.key,
    required this.section,
    this.onSourceTap,
  });

  @override
  Widget build(BuildContext context) {
    if (section.readings.isEmpty) return const SizedBox.shrink();
    final c = context.sw;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: c.surfaceSub,
        borderRadius: BorderRadius.circular(c.isLight ? 20 : 16),
        border: c.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(c),

          // Reference range once, when every reading shares it
          if (section.hasCommonReferenceRange &&
              section.commonReferenceRange != null)
            _buildCommonRefRange(c),

          // Note when the ranges differ between labs
          if (!section.hasCommonReferenceRange &&
              _hasAnyRefRange(section.readings))
            _buildVaryingRefRangeNote(c),

          const SizedBox(height: 4),
          _buildReadingsTable(c),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildHeader(SwaivaColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 6),
      child: Row(
        children: [
          const IconChip(Icons.biotech_outlined, size: 26, iconSize: 15),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              section.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.cardTitle.copyWith(color: c.text),
            ),
          ),
          if (section.unit != null && section.unit!.isNotEmpty)
            SwaivaBadge(text: section.unit!, type: BadgeType.neutral),
        ],
      ),
    );
  }

  Widget _buildCommonRefRange(SwaivaColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 2),
      child: Row(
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
              section.commonReferenceRange!,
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
    );
  }

  Widget _buildVaryingRefRangeNote(SwaivaColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 2),
      child: Text(
        'Reference ranges vary by laboratory assay',
        style: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 11,
          fontStyle: FontStyle.italic,
          color: c.textMuted,
        ),
      ),
    );
  }

  Widget _buildReadingsTable(SwaivaColors c) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      itemCount: section.readings.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, thickness: 1, color: c.lineSoft),
      itemBuilder: (context, index) =>
          _buildReadingRow(c, section.readings[index]),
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
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
          child: Row(
            children: [
              // Value and unit
              Expanded(
                flex: 4,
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
                        reading.formattedRefRange != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Ref: ${reading.formattedRefRange!}',
                        style: TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 11,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Date, lab and the [n] source number
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reading.formattedDate,
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            reading.labName ?? 'Report',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 11,
                              color: c.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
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
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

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

  bool _hasAnyRefRange(List<LabReadingModel> readings) {
    return readings.any((r) => r.formattedRefRange != null);
  }
}
