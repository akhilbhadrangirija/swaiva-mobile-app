import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/models/structured_health_response.dart';

/// Compact, expandable source citations section eliminating duplicated lab values
/// while preserving full traceability and provenance navigation.
class SourceCitationSection extends StatefulWidget {
  final List<SourceCitationModel> sources;
  final ValueChanged<SourceCitationModel>? onSourceTap;
  final bool initialExpanded;

  const SourceCitationSection({
    super.key,
    required this.sources,
    this.onSourceTap,
    this.initialExpanded = false,
  });

  @override
  State<SourceCitationSection> createState() => _SourceCitationSectionState();
}

class _SourceCitationSectionState extends State<SourceCitationSection> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    // Default to collapsed when there are 3 or more sources; expanded if 1-2
    _isExpanded = widget.initialExpanded || widget.sources.length <= 2;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sources.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x0A155E9F),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0x1F155E9F),
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row with count and Expand/Collapse toggle
          InkWell(
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
            },
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.description_outlined,
                    size: 15,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sources (${widget.sources.length})',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.paperStrong,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0x141F3447),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isExpanded ? 'Collapse' : 'Show',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334E68),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _isExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 14,
                          color: const Color(0xFF334E68),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Collapsible List of Sources
          if (_isExpanded) ...[
            const Divider(
              height: 1,
              thickness: 0.5,
              color: Color(0x1F1F3447),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(
                children: widget.sources.map((src) {
                  return _buildSourceTile(src);
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSourceTile(SourceCitationModel src) {
    return InkWell(
      onTap: () {
        if (widget.onSourceTap != null) {
          widget.onSourceTap!(src);
        }
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Citation badge [1]
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: const Color(0x1F155E9F),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Center(
                child: Text(
                  '${src.index}',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Source description: Lab Name · Date · Page N
            Expanded(
              child: Text(
                src.formattedCitation,
                style: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 12,
                  color: AppColors.paperStrong,
                  height: 1.3,
                ),
              ),
            ),

            const SizedBox(width: 6),

            // Open document action pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
              decoration: BoxDecoration(
                color: const Color(0x14155E9F),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0x26155E9F),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Page ${src.pageNum}',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 9,
                    color: AppColors.accent,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
