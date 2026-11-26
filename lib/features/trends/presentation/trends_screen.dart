import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../vault/presentation/vault_providers.dart';
import '../domain/trend_calculator.dart';
import 'widgets/biomarker_trend_chart.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Primary Destination: Longitudinal Comparison & Biomarker Trends
class TrendsScreen extends ConsumerWidget {
  const TrendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);
    final documents = ref.watch(documentListProvider);

    // Query all observations across all documents
    final allObservations = documents
        .expand(
          (d) => db.getObservationsForDocument(d.id, profileId: profileId),
        )
        .toList();
    final trends = TrendCalculator.computeTrends(allObservations, minCount: 2);

    // Single observations that don't have a trend yet
    final groupedCodes = allObservations.map((o) => o.canonicalCode).toSet();
    final trendingCodes = trends.map((t) => t.canonicalCode).toSet();
    final singleCodes = groupedCodes.difference(trendingCodes).toList();

    // One reading only: show the report's own test name, never the code.
    final singles = <String, ObservationEntry>{};
    for (final o in allObservations) {
      if (!singleCodes.contains(o.canonicalCode)) continue;
      final prev = singles[o.canonicalCode];
      if (prev == null || o.observedAt > prev.observedAt) {
        singles[o.canonicalCode] = o;
      }
    }

    final c = context.sw;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      'Trends',
                      style: AppTypography.h1.copyWith(color: c.title),
                    ),
                  ),
                ),
                SwInfoButton(
                  tooltip: 'About trends',
                  onTap: () => showSwInfo(
                    context,
                    title: 'About trends',
                    points: const [
                      SwInfoPoint(
                        icon: Icons.phone_android_rounded,
                        text: 'Calculated on your phone from your reports.',
                      ),
                      SwInfoPoint(
                        icon: Icons.compare_arrows_rounded,
                        text: 'Compares the numbers printed in each report.',
                      ),
                      SwInfoPoint(
                        icon: Icons.block_rounded,
                        text: 'Does not interpret what they mean for you.',
                      ),
                      SwInfoPoint(
                        icon: Icons.straighten_rounded,
                        text: 'One unit per trend.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (trends.isEmpty)
              _buildEmptyState(context, ref)
            else ...[
              for (final summary in trends)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: BiomarkerTrendChart(
                    summary: summary,
                    onPointTap: (point) {
                      context.push(
                        '/provenance-viewer',
                        extra: {
                          'documentId': point.docId,
                          'initialPage': point.pageNum,
                          'highlightBbox': point.boundingBox,
                          'testName': point.canonicalCode,
                          'testValue': '${point.valueText} ${point.unit ?? ""}',
                          'observationId': point.id,
                        },
                      );
                    },
                  ),
                ),
              if (singles.isNotEmpty)
                SwListCard(
                  key: const ValueKey('trends-single-card'),
                  icon: Icons.looks_one_outlined,
                  iconTone: IconChipTone.violet,
                  title: '${singles.length} with one reading',
                  showChevron: true,
                  onTap: () => showSwSheet<void>(
                    context,
                    (ctx) => SwSheet(
                      title: 'One reading',
                      children: [
                        for (final o in singles.values)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: SwListCard(
                              icon: Icons.science_outlined,
                              title: o.rawTestName,
                              meta: '${o.valueText} ${o.unit ?? ""}'.trim(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: EmptyState(
        icon: Icons.trending_up_rounded,
        title: 'No trends yet',
        action: SwButton(
          'Load samples',
          icon: Icons.dataset_outlined,
          small: true,
          expand: false,
          onPressed: () async {
            await ref.read(documentListProvider.notifier).seedDemoData();
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Samples loaded')));
            }
          },
        ),
      ),
    );
  }
}
