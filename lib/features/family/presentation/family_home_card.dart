import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import 'family_providers.dart';

/// Home entry to Family: an action card with the unread alert count.
class FamilyHomeCard extends ConsumerWidget {
  const FamilyHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(familyPairProvider);
    final unread = ref
        .watch(familyInboxProvider)
        .where((e) => !e.isRead)
        .length;
    return SwActionCard(
      key: const ValueKey('family-home-card'),
      icon: unread > 0
          ? Icons.notifications_active_outlined
          : Icons.family_restroom_outlined,
      tone: unread > 0 ? IconChipTone.violet : IconChipTone.green,
      label: pair == null ? 'Family' : pair.displayName,
      badgeCount: unread,
      semanticLabel: unread > 0
          ? 'Family, $unread new ${unread == 1 ? 'alert' : 'alerts'}'
          : null,
      onTap: () => context.push('/family'),
    );
  }
}
