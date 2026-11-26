import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../shared/widgets/sw_components.dart';
import '../../../vault/presentation/vault_providers.dart';

/// Page heading shared by the Timeline and Trends views: the owner's lead
/// line, "Timeline", and the two-option "Timeline views" switch. Both views
/// live in the Timeline tab, so the switch only changes the route.
class TimelineViewsHeader extends ConsumerWidget {
  /// 0 = Timeline, 1 = Trends.
  final int selected;
  const TimelineViewsHeader({super.key, required this.selected});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final name = (db.getSetting('user_profile_name') ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SubviewHeader(
          eyebrow: name.isEmpty ? 'Your' : "$name's",
          title: 'Timeline',
        ),
        const SizedBox(height: 10),
        SwSegmented(
          labels: const ['Timeline', 'Trends'],
          selected: selected,
          semanticLabel: 'Timeline views',
          keys: const [
            ValueKey('timeline-view-timeline'),
            ValueKey('timeline-view-trends'),
          ],
          onSelected: (i) {
            if (i == selected) return;
            context.go(i == 0 ? '/timeline' : '/trends');
          },
        ),
      ],
    );
  }
}
