import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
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
        .expand((d) => db.getObservationsForDocument(d.id, profileId: profileId))
        .toList();
    final trends = TrendCalculator.computeTrends(allObservations, minCount: 2);

    // Single observations that don't have a trend yet
    final groupedCodes = allObservations.map((o) => o.canonicalCode).toSet();
    final trendingCodes = trends.map((t) => t.canonicalCode).toSet();
    final singleCodes = groupedCodes.difference(trendingCodes).toList();

    final c = context.sw;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SubviewHeader(
              eyebrow: 'LONGITUDINAL COMPARISON',
              title: 'See what\n',
              titleEm: 'changed.',
              lede:
                  'Tests in two or more of your reports, compared with maths on this phone.',
            ),
            const SizedBox(height: 8),

            // Main Trends List or Empty State
            if (trends.isEmpty)
              _buildEmptyState(context, ref)
            else ...[
              ...trends.map((summary) {
                return BiomarkerTrendChart(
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
                );
              }),

              // `.disclaimer`
              if (singleCodes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14, left: 4, right: 4),
                  child: Text(
                    '${singleCodes.length} more test${singleCodes.length > 1 ? "s have" : " has"} only one reading so far: ${singleCodes.join(", ")}.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      height: 1.5,
                      color: c.textMuted,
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
        title: 'Longitudinal Biomarker Trends',
        body: 'Trends appear once the same test shows up in two or more '
            'reports. Swaiva calculates point deltas and percent changes '
            'with 100% on-device math.',
        action: SwButton(
          'Load Sample Lab Reports',
          icon: Icons.dataset_outlined,
          small: true,
          expand: false,
          onPressed: () async {
            await ref.read(documentListProvider.notifier).seedDemoData();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Sample lab reports loaded! Trends now active.',
                  ),
                ),
              );
            }
          },
        ),
      ),
    );
  }
}
