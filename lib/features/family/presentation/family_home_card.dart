import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_badge.dart';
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
    final c = context.sw;
    return SwTile(
      key: const ValueKey('family-home-card'),
      onTap: () => context.push('/family'),
      radius: c.isLight ? 28 : 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          IconChip(
            unread > 0
                ? Icons.notifications_active_outlined
                : Icons.family_restroom_outlined,
            tone: unread > 0 ? IconChipTone.violet : IconChipTone.green,
            size: 42,
            iconSize: 20,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Family',
                  style: AppTypography.cardTitle.copyWith(color: c.text),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400,
                    color: unread > 0 ? c.text : c.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (unread > 0) ...[
            SwaivaBadge(text: '$unread NEW', type: BadgeType.high),
            const SizedBox(width: 8),
          ],
          Icon(Icons.chevron_right_rounded, size: 20, color: c.textMuted),
        ],
      ),
    );
  }
}
