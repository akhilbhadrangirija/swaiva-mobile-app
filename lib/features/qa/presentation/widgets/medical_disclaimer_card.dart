import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';

/// Concise, subtle medical disclaimer card emphasizing that results are an objective
/// summary of lab records and must be discussed with a healthcare provider.
class MedicalDisclaimerCard extends StatelessWidget {
  final String text;

  const MedicalDisclaimerCard({
    super.key,
    this.text =
        'These results are an objective summary of your uploaded lab reports. Discuss them with your healthcare provider to understand their significance for your care.',
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    // `.disc`: a quiet line under the answer, no box.
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1.5, right: 6),
            child: Icon(
              Icons.info_outline_rounded,
              size: 13,
              color: c.textMuted,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 11.5,
                height: 1.45,
                color: c.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
