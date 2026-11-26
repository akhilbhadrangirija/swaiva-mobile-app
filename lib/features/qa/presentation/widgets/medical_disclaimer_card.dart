import 'package:flutter/material.dart';

import '../../../../shared/widgets/sw_cards.dart';

/// The medical disclaimer, one tap away: an info button in the answer footer
/// that opens the full text (objective summary of the reports, discuss with
/// a healthcare provider).
class MedicalDisclaimerCard extends StatelessWidget {
  final String text;

  const MedicalDisclaimerCard({
    super.key,
    this.text = 'These results are an objective summary of your uploaded lab reports. Discuss them with your healthcare provider to understand their significance for your care.',
  });

  @override
  Widget build(BuildContext context) {
    return SwInfoButton(
      tooltip: 'Medical disclaimer',
      onTap: () => showSwInfo(
        context,
        title: 'Not medical advice',
        points: [
          SwInfoPoint(icon: Icons.medical_information_outlined, text: text),
        ],
      ),
    );
  }
}
