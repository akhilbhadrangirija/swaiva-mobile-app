import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/dashed_rrect_painter.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../timeline/presentation/widgets/timeline_views_header.dart';
import '../../vault/presentation/vault_providers.dart';
import '../domain/trend_calculator.dart';
import 'widgets/biomarker_trend_chart.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// The Timeline tab's second view: longitudinal comparison and biomarker
/// trends. The newest trend is shown in full, the others as a grid.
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

    void openSource(ObservationEntry point) {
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
    }

    final c = context.sw;
    final others = trends.skip(1).toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 180),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TimelineViewsHeader(selected: 1),
            const SizedBox(height: 14),
            if (trends.isEmpty)
              _buildEmptyState(context, ref)
            else ...[
              BiomarkerTrendChart(
                summary: trends.first,
                featured: true,
                onPointTap: openSource,
              ),
              if (others.isNotEmpty || singles.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 22, 0, 12),
                  child: Text(
                    'OTHER TESTS',
                    style: AppTypography.section.copyWith(color: c.textSoft),
                  ),
                ),
                _grid([
                  for (final summary in others)
                    BiomarkerTrendChart(
                      summary: summary,
                      onPointTap: openSource,
                    ),
                  if (singles.isNotEmpty) _singlesCard(context, singles),
                ]),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'Calculated on this phone from your reports. '
                        'Swaiva compares the numbers; it does not say what '
                        'they mean for you.',
                        style: AppTypography.cardSub.copyWith(
                          color: c.textMuted,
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
                            text:
                                'Compares the numbers printed in each report.',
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
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Two columns of equal-width cells, rows as tall as their tallest cell.
  Widget _grid(List<Widget> cells) {
    return Column(
      children: [
        for (var i = 0; i < cells.length; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i + 2 < cells.length ? 10 : 0),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cells[i]),
                  const SizedBox(width: 10),
                  Expanded(
                    child: i + 1 < cells.length
                        ? cells[i + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Dashed cell for tests with a single reading; tap lists them all.
  Widget _singlesCard(
    BuildContext context,
    Map<String, ObservationEntry> singles,
  ) {
    final c = context.sw;
    final shown = singles.values.take(3).toList();
    return InkWell(
      key: const ValueKey('trends-single-card'),
      borderRadius: BorderRadius.circular(c.radiusButton),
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
      child: CustomPaint(
        painter: DashedRRectPainter(
          color: c.chipLine,
          borderRadius: c.radiusButton,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${singles.length} with one reading',
                style: AppTypography.cardSub.copyWith(
                  fontWeight: FontWeight.w500,
                  color: c.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              for (final o in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          o.rawTestName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.cardSub.copyWith(
                            fontSize: 13,
                            color: c.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        o.valueText,
                        style: AppTypography.cardSub.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: switch (o.abnormalFlag) {
                            AbnormalFlag.high => c.highFg,
                            AbnormalFlag.low => c.lowFg,
                            _ => c.text,
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 2),
              Text(
                'A trend appears after a second reading.',
                style: AppTypography.cardSub.copyWith(
                  fontSize: 11,
                  color: c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return EmptyState(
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
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Samples loaded')));
          }
        },
      ),
    );
  }
}
