import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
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

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x0A155E9F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0x1F155E9F),
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section Header
          _buildHeader(context),

          // Common Reference Range (if shared across all readings)
          if (section.hasCommonReferenceRange && section.commonReferenceRange != null)
            _buildCommonRefRange(),

          // Informational note if reference ranges vary across labs
          if (!section.hasCommonReferenceRange && _hasAnyRefRange(section.readings))
            _buildVaryingRefRangeNote(),

          const SizedBox(height: 4),

          // Table / Row list of readings
          _buildReadingsTable(context),

          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: const Color(0x1F155E9F),
              borderRadius: BorderRadius.circular(7),
            ),
            child: const Icon(
              Icons.biotech_outlined,
              size: 14,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              section.title,
              style: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.paperStrong,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (section.unit != null && section.unit!.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0x141F3447),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                section.unit!,
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334E68),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCommonRefRange() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Row(
        children: [
          const Text(
            'Reference range: ',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 11,
              color: Color(0xFF334E68),
            ),
          ),
          Text(
            section.commonReferenceRange!,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.paperStrong,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVaryingRefRangeNote() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Text(
        'Reference ranges vary by laboratory assay',
        style: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 10.5,
          fontStyle: FontStyle.italic,
          color: Color(0xFF334E68),
        ),
      ),
    );
  }

  Widget _buildReadingsTable(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      itemCount: section.readings.length,
      separatorBuilder: (_, _) => const Divider(
        height: 1,
        thickness: 0.5,
        color: Color(0x1F1F3447),
      ),
      itemBuilder: (context, index) {
        final reading = section.readings[index];
        return _buildReadingRow(reading);
      },
    );
  }

  Widget _buildReadingRow(LabReadingModel reading) {
    return InkWell(
      onTap: () {
        if (onSourceTap != null) {
          onSourceTap!(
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
        }
      },
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left: Value and unit (prominent)
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reading.formattedValue,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.paperStrong,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (!section.hasCommonReferenceRange &&
                      reading.formattedRefRange != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Ref: ${reading.formattedRefRange!}',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 9.5,
                        color: Color(0xFF334E68),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(width: 8),

            // Middle: Date and Lab Name (secondary) with citation marker [1]
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reading.formattedDate,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.paperStrong,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          reading.labName ?? 'Report',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 10.5,
                            color: Color(0xFF334E68),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                        decoration: BoxDecoration(
                          color: const Color(0x1F155E9F),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '[${reading.sourceIndex}]',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontMono,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            // Right: Subtle Status Indicator
            _buildStatusBadge(reading.status),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(LabStatus status) {
    Color bg;
    Color fg;
    Color border;

    switch (status) {
      case LabStatus.normal:
        bg = const Color(0x1F3D9A7A);
        fg = const Color(0xFF1B6347);
        border = const Color(0x383D9A7A);
        break;
      case LabStatus.aboveRange:
        bg = const Color(0x1FD9773F);
        fg = const Color(0xFF9A3F10);
        border = const Color(0x38D9773F);
        break;
      case LabStatus.belowRange:
        bg = const Color(0x1F8B7CF0);
        fg = const Color(0xFF4A3AA8);
        border = const Color(0x388B7CF0);
        break;
      case LabStatus.outOfRange:
        bg = const Color(0x1FD3A21C);
        fg = const Color(0xFF855D00);
        border = const Color(0x38D3A21C);
        break;
      case LabStatus.unknown:
        bg = const Color(0x0F1F3447);
        fg = const Color(0xFF334E68);
        border = const Color(0x1A1F3447);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  bool _hasAnyRefRange(List<LabReadingModel> readings) {
    return readings.any((r) => r.formattedRefRange != null);
  }
}
