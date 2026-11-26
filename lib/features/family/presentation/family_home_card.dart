import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../records/presentation/widgets/profile_card.dart';
import 'family_providers.dart';

/// Home's family block: the paired phone's card when paired, otherwise a
/// compact row that leads to Family.
class FamilyHomeCard extends ConsumerWidget {
  const FamilyHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(familyPairProvider);
    if (pair == null) {
      return const FamilyPairPrompt(key: ValueKey('family-home-card'));
    }
    return const PairedProfileCard(showDetails: true);
  }
}

/// Outlined row "Pair a family phone" leading to Family.
class FamilyPairPrompt extends StatelessWidget {
  const FamilyPairPrompt({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Semantics(
      button: true,
      child: SwTile(
        outlined: true,
        borderColor: c.familyBorder,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => context.push('/family'),
        child: Row(
          children: [
            const IconChip(
              Icons.family_restroom_outlined,
              tone: IconChipTone.indigo,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pair a family phone',
                    style: AppTypography.cardTitle.copyWith(color: c.text),
                  ),
                  Text(
                    'Get out-of-range alerts, no values shared',
                    maxLines: 2,
                    style: AppTypography.cardSub.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}
