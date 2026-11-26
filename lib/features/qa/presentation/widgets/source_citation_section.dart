import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../domain/models/structured_health_response.dart';

/// Compact, expandable source citations section eliminating duplicated lab values
/// while preserving full traceability and provenance navigation.
class SourceCitationSection extends StatefulWidget {
  final List<SourceCitationModel> sources;
  final ValueChanged<SourceCitationModel>? onSourceTap;
  final bool initialExpanded;

  /// Inside the answer's Details expander: a heading and the list, no frame.
  final bool embedded;

  const SourceCitationSection({
    super.key,
    required this.sources,
    this.onSourceTap,
    this.initialExpanded = false,
    this.embedded = false,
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
    final c = context.sw;
    final radius = BorderRadius.circular(c.isLight ? 18 : 14);

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              'Sources (${widget.sources.length})',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
          ),
          for (final src in widget.sources) _buildSourceTile(c, src),
        ],
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: c.surfaceSub,
        borderRadius: radius,
        border: c.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: count and Show / Collapse
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 15,
                      color: c.textSoft,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Sources (${widget.sources.length})',
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: c.neutralBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _isExpanded ? 'Collapse' : 'Show',
                            style: TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: c.neutralFg,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            _isExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 14,
                            color: c.neutralFg,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Collapsible list of sources
          if (_isExpanded) ...[
            Divider(height: 1, thickness: 1, color: c.lineSoft),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(
                children: [
                  for (final src in widget.sources) _buildSourceTile(c, src),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSourceTile(SwaivaColors c, SourceCitationModel src) {
    return InkWell(
      onTap: () => widget.onSourceTap?.call(src),
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              // `.cite` number, matching the [n] links in the answer
              Container(
                constraints: const BoxConstraints(minWidth: 22),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: c.citeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${src.index}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: c.citeFg,
                  ),
                ),
              ),
              const SizedBox(width: 9),

              // Lab name · date · page
              Expanded(
                child: Text(
                  src.formattedCitation,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 12.5,
                    height: 1.35,
                    color: c.text,
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // Opens the page in the report viewer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: c.citeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Page ${src.pageNum}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: c.citeFg,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 11,
                      color: c.citeFg,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
