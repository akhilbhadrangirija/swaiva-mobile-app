import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import 'family_providers.dart';

/// Home entry to Family: pair status and unread alerts.
class FamilyHomeCard extends ConsumerWidget {
  const FamilyHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(familyPairProvider);
    final unread = ref.watch(familyInboxProvider).where((e) => !e.isRead).length;
    final subtitle = unread > 0
        ? '$unread new ${unread == 1 ? 'alert' : 'alerts'}'
        : pair == null
        ? 'Pair with a family member'
        : 'Paired with ${pair.displayName}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.deep,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: const ValueKey('family-home-card'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/family'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  unread > 0
                      ? Icons.notifications_active_outlined
                      : Icons.family_restroom_outlined,
                  color: unread > 0 ? AppColors.high : AppColors.electric,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Family',
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.bright,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 13,
                          color: AppColors.softText,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
