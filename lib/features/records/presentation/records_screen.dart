import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../family/presentation/family_home_card.dart';
import '../../family/presentation/family_providers.dart';
import '../../vault/presentation/document_ingestion_service.dart';
import 'widgets/hero_glow.dart';
import 'widgets/profile_card.dart';
import 'widgets/recent_records_card.dart';

/// The Records tab (Emerald, D-052): add a record, this phone's owner card,
/// the paired family phone and the recently added records.
class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sw;
    final snap = ref.watch(ownerSnapshotProvider);
    final pair = ref.watch(familyPairProvider);

    void openAdd() => DocumentIngestionService.showAddRecordSheet(
      context: context,
      ref: ref,
      onDone: () => context.go('/timeline'),
    );

    return Stack(
      children: [
        const HeroGlow(),
        ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 180),
          children: [
            const SubviewHeader(eyebrow: 'Your', title: 'Records'),
            const SizedBox(height: 12),
            SwButton(
              'Add a record',
              key: const Key('records-add'),
              icon: Icons.add_rounded,
              onPressed: openAdd,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Scan, upload, or share a PDF from WhatsApp to Swaiva',
                style: TextStyle(fontSize: 12, color: c.textMuted),
              ),
            ),
            const SectionHead('This phone'),
            const OwnerProfileCard(),
            SectionHead(
              'Family · paired phone',
              trailing: SwPillButton(
                'Manage',
                key: const ValueKey('records-family-manage'),
                onTap: () => context.push('/family'),
              ),
            ),
            if (pair == null)
              const FamilyPairPrompt(key: ValueKey('records-pair'))
            else ...[
              const PairedProfileCard(showDetails: true),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                child: Text(
                  'One owner per phone. ${pair.displayName} keeps their '
                  'records on their own phone and shares out-of-range '
                  'alerts only.',
                  key: const ValueKey('records-family-note'),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: c.textMuted,
                  ),
                ),
              ),
            ],
            const SectionHead('Recently added'),
            if (snap.documents.isEmpty)
              EmptyState(
                icon: Icons.folder_open_rounded,
                title: 'No records yet',
                body: 'Add a report and it shows up here.',
                action: SwButton.ghost(
                  'Add a record',
                  small: true,
                  expand: false,
                  onPressed: openAdd,
                ),
              )
            else
              RecentRecordsCard(
                documents: snap.documents,
                observationsByDoc: snap.observationsByDoc,
                limit: 4,
              ),
          ],
        ),
      ],
    );
  }
}
