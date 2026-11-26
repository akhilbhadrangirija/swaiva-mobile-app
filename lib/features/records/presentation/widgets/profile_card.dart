import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/database/models/document_entry.dart';
import '../../../../core/database/models/observation_entry.dart';
import '../../../../shared/widgets/sw_cards.dart';
import '../../../../shared/widgets/sw_components.dart';
import '../../../family/presentation/family_providers.dart';
import '../../../profiles/presentation/active_profile_provider.dart';
import '../../../trends/domain/trend_calculator.dart';
import '../../../vault/presentation/vault_providers.dart';

/// What the owner card and Home count, from the phone's own database.
class OwnerSnapshot {
  final List<DocumentEntry> documents;
  final Map<String, List<ObservationEntry>> observationsByDoc;
  final int outOfRange;
  final List<BiomarkerTrendSummary> trends;
  final DateTime? lastUpdated;
  const OwnerSnapshot({
    required this.documents,
    required this.observationsByDoc,
    required this.outOfRange,
    required this.trends,
    required this.lastUpdated,
  });
}

final ownerSnapshotProvider = Provider<OwnerSnapshot>((ref) {
  final documents = ref.watch(documentListProvider);
  final db = ref.watch(databaseProvider);
  final profileId = ref.watch(activeProfileIdProvider);
  final byDoc = {
    for (final d in documents)
      d.id: db.getObservationsForDocument(d.id, profileId: profileId),
  };
  final all = byDoc.values.expand((o) => o).toList();
  final outOfRange = all
      .where(
        (o) =>
            o.abnormalFlag == AbnormalFlag.high ||
            o.abnormalFlag == AbnormalFlag.low,
      )
      .length;
  int? latest;
  for (final d in documents) {
    final t = d.reportDate ?? d.importedAt;
    if (latest == null || t > latest) latest = t;
  }
  return OwnerSnapshot(
    documents: documents,
    observationsByDoc: byDoc,
    outOfRange: outOfRange,
    trends: TrendCalculator.computeTrends(all, minCount: 2),
    lastUpdated: latest == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(latest),
  );
});

/// The owner's name from the stored profile; "You" when none is stored.
final ownerNameProvider = Provider<String>((ref) {
  final raw = ref.watch(databaseProvider).getSetting('user_profile_name');
  final name = (raw ?? '').trim();
  return name.isEmpty ? 'You' : name;
});

String _two(int n) => n.toString().padLeft(2, '0');

/// The profile card of the design: ringed avatar, name, chip, three tinted
/// stat tiles, a fade divider and a footer row (a pill and "View Details").
class SwProfileCard extends StatelessWidget {
  final String name;
  final String chip;
  final bool family;
  final List<SwStatCard> tiles;
  final String pillLabel;
  final String pillValue;
  final VoidCallback? onDetails;
  final Key? detailsKey;
  const SwProfileCard({
    super.key,
    required this.name,
    required this.chip,
    required this.tiles,
    required this.pillLabel,
    required this.pillValue,
    this.family = false,
    this.onDetails,
    this.detailsKey,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return SwCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SwAvatar(name: name, family: family),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.h3.copyWith(color: c.title),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: family ? c.familyBg : c.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        chip,
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: family ? c.familyFg : c.onPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: tiles[i]),
              ],
            ],
          ),
          const SizedBox(height: 16),
          const SwFadeDivider(),
          const SizedBox(height: 16),
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: c.neutralBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$pillLabel ',
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: c.textSoft,
                          ),
                        ),
                        TextSpan(
                          text: pillValue,
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (onDetails != null) ...[
                const SizedBox(width: 8),
                SwButton(
                  'View Details',
                  key: detailsKey,
                  small: true,
                  expand: false,
                  onPressed: onDetails,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The owner's card: name from the stored profile, counts from the database,
/// the newest report date. "View Details" opens the Timeline when
/// [showDetails] is set.
class OwnerProfileCard extends ConsumerWidget {
  final bool showDetails;
  const OwnerProfileCard({super.key, this.showDetails = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ownerSnapshotProvider);
    final name = ref.watch(ownerNameProvider);
    return SwProfileCard(
      key: const ValueKey('owner-profile-card'),
      name: name,
      chip: 'You · This phone',
      tiles: [
        SwStatCard(
          value: _two(s.documents.length),
          label: s.documents.length == 1 ? 'Record' : 'Records',
          icon: Icons.description_outlined,
          tint: IconChipTone.sky,
        ),
        SwStatCard(
          value: _two(s.outOfRange),
          label: 'Out of Range',
          icon: Icons.priority_high_rounded,
          tint: IconChipTone.pink,
        ),
        SwStatCard(
          value: _two(s.trends.length),
          label: 'Labs Tracked',
          icon: Icons.science_outlined,
          tint: IconChipTone.violet,
        ),
      ],
      pillLabel: 'LAST UPDATED :',
      pillValue: s.lastUpdated == null
          ? 'No records yet'
          : DateFormat('d MMM, yyyy').format(s.lastUpdated!),
      onDetails: showDetails ? () => context.go('/timeline') : null,
      detailsKey: const ValueKey('owner-card-details'),
    );
  }
}

/// The paired phone's card: the name kept on this phone, and counts of the
/// alerts received. Alerts hold test names and a direction only, never values.
class PairedProfileCard extends ConsumerWidget {
  final bool showDetails;
  const PairedProfileCard({super.key, this.showDetails = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(familyPairProvider);
    if (pair == null) return const SizedBox.shrink();
    final inbox = ref.watch(familyInboxProvider);
    final unread = inbox.where((e) => !e.isRead).length;
    final tests = {
      for (final e in inbox)
        for (final i in e.items) i.test.toLowerCase(),
    };
    final latest = inbox.isEmpty
        ? null
        : inbox.reduce((a, b) => a.receivedAt >= b.receivedAt ? a : b);
    return SwProfileCard(
      key: const ValueKey('paired-profile-card'),
      name: pair.displayName,
      chip: 'Paired phone',
      family: true,
      tiles: [
        SwStatCard(
          value: _two(inbox.length),
          label: inbox.length == 1 ? 'Alert' : 'Alerts',
          icon: Icons.notifications_none_rounded,
          tint: IconChipTone.sky,
        ),
        SwStatCard(
          value: _two(unread),
          label: 'Unread',
          icon: Icons.mark_email_unread_outlined,
          tint: IconChipTone.pink,
        ),
        SwStatCard(
          value: _two(tests.length),
          label: 'Tests Flagged',
          icon: Icons.flag_outlined,
          tint: IconChipTone.violet,
        ),
      ],
      pillLabel: 'LAST ALERT :',
      pillValue: latest?.relativeDate ?? 'None yet',
      onDetails: showDetails ? () => context.push('/family') : null,
      detailsKey: const ValueKey('paired-card-details'),
    );
  }
}
