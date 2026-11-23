import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';

/// Optional expandable "How was this calculated?" section providing transparent
/// on-device deterministic calculation details without cluttering default user UI.
class CalculationDetailsCard extends StatefulWidget {
  final String details;

  const CalculationDetailsCard({
    super.key,
    required this.details,
  });

  @override
  State<CalculationDetailsCard> createState() => _CalculationDetailsCardState();
}

class _CalculationDetailsCardState extends State<CalculationDetailsCard> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.details.trim().isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Expandable trigger button
          InkWell(
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
            },
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 14,
                    color: const Color(0xFF334E68),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'How was this calculated?',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                      decoration: TextDecoration.underline,
                      decorationColor: Color(0x66155E9F),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Expanded Content
          if (_isExpanded)
            Container(
              margin: const EdgeInsets.only(top: 4, bottom: 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0x0A000000),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0x1F000000),
                  width: 0.8,
                ),
              ),
              child: Text(
                widget.details,
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 10,
                  height: 1.45,
                  color: AppColors.paperStrong,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
