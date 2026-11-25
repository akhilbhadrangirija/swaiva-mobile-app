import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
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

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Header: Eyebrow + Title + Subtitle
            const Text('LONGITUDINAL COMPARISON', style: AppTypography.eyebrow),
            const SizedBox(height: 6),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 35,
                  fontWeight: FontWeight.w500,
                  height: 1.06,
                  letterSpacing: -1.8,
                  color: Color(0xFFEEF7FF),
                ),
                children: [
                  TextSpan(text: 'See what\n'),
                  TextSpan(
                    text: 'changed.',
                    style: TextStyle(
                      color: Color(0xFF89C6FF),
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tests that appear in two or more reports, compared with on-device math.',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 14,
                height: 1.5,
                color: Color(0xFF8CA0B1),
              ),
            ),
            const SizedBox(height: 16),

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

              if (singleCodes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14, left: 6, right: 6),
                  child: Text(
                    '${singleCodes.length} more test${singleCodes.length > 1 ? "s have" : " has"} only one reading so far: ${singleCodes.join(", ")}.',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 12,
                      height: 1.5,
                      color: AppColors.muted,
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
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0x08FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x1FCADDEF)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Color(0x1F6FB1FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.auto_graph_rounded,
              size: 36,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Longitudinal Biomarker Trends',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.bright,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Trends appear once the same test shows up in two or more reports. '
            'Swaiva calculates point deltas and percent changes with 100% on-device math.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 14,
              height: 1.5,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () async {
              await ref.read(documentListProvider.notifier).seedDemoData();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Sample lab reports loaded! Trends now active.',
                    ),
                    backgroundColor: AppColors.soft,
                  ),
                );
              }
            },
            icon: const Icon(Icons.dataset_outlined, size: 16),
            label: const Text('Load Sample Lab Reports'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
