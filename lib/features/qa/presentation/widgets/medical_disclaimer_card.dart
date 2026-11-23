import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';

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
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x0C1F3447),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0x1F1F3447),
          width: 0.8,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1.5, right: 7),
            child: Icon(
              Icons.info_outline_rounded,
              size: 13,
              color: Color(0xFF334E68),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 10.5,
                height: 1.4,
                color: Color(0xFF334E68),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
