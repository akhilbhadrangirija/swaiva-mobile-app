import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';

/// Optional expandable "How was this calculated?" section providing transparent
/// on-device deterministic calculation details without cluttering default user UI.
class CalculationDetailsCard extends StatefulWidget {
  final String details;

  /// Inside the answer's Details expander: a label and the working, no
  /// trigger of its own.
  final bool embedded;

  const CalculationDetailsCard({
    super.key,
    required this.details,
    this.embedded = false,
  });

  @override
  State<CalculationDetailsCard> createState() => _CalculationDetailsCardState();
}

class _CalculationDetailsCardState extends State<CalculationDetailsCard> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.details.trim().isEmpty) return const SizedBox.shrink();
    final c = context.sw;

    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How was this calculated?',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.details,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 11.5,
                height: 1.5,
                color: c.textSoft,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Expandable trigger
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isExpanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_right_rounded,
                      size: 16,
                      color: c.link,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'How was this calculated?',
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.link,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // `.calc`: the working, shown on request.
          if (_isExpanded)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 4, bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              decoration: BoxDecoration(
                color: c.surfaceSub,
                borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
                border: c.cardBorder,
              ),
              child: Text(
                widget.details,
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11.5,
                  height: 1.5,
                  color: c.textSoft,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
