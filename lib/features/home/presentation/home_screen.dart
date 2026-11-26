import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/sparkline_chart.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_logo.dart';
import '../../trends/domain/trend_calculator.dart';
import '../../vault/presentation/document_ingestion_service.dart';
import '../../family/presentation/family_home_card.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../../qa/presentation/visit_brief_request.dart';

/// Primary Destination: Home as a stack of small cards (D-049).
class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onScanTap;
  final VoidCallback? onUploadTap;

  const HomeScreen({super.key, this.onScanTap, this.onUploadTap});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _isIngesting = false;

  Future<void> _handleScan() async {
    if (widget.onScanTap != null) {
      widget.onScanTap!();
      return;
    }
    setState(() => _isIngesting = true);
    try {
      final count = await DocumentIngestionService.scanDocument(
        context: context,
        ref: ref,
        onProgress: (_) {},
      );
      if (count != null && mounted) {
        context.go('/timeline');
      }
    } finally {
      if (mounted) setState(() => _isIngesting = false);
    }
  }

  Future<void> _handleUpload() async {
    if (widget.onUploadTap != null) {
      widget.onUploadTap!();
      return;
    }
    setState(() => _isIngesting = true);
    try {
      final count = await DocumentIngestionService.pickFiles(
        context: context,
        ref: ref,
        onProgress: (_) {},
      );
      if (count != null && mounted) {
        context.go('/timeline');
      }
    } finally {
      if (mounted) setState(() => _isIngesting = false);
    }
  }

  void _openAddRecordSheet() {
    DocumentIngestionService.showAddRecordSheet(
      context: context,
      ref: ref,
      onScanSelected: _handleScan,
      onPickSelected: _handleUpload,
      onDone: () {
        if (mounted) context.go('/timeline');
      },
    );
  }

  void _openVisitBrief() {
    ref.read(visitBriefRequestProvider.notifier).state++;
    context.go('/ask-prep');
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(documentListProvider);
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);

    final observationsByDoc = {
      for (final d in documents)
        d.id: db.getObservationsForDocument(d.id, profileId: profileId),
    };
    final allObservations = observationsByDoc.values.expand((o) => o).toList();
    final trends = TrendCalculator.computeTrends(allObservations, minCount: 2);
    final outOfRange = allObservations
        .where(
          (o) =>
              o.abnormalFlag == AbnormalFlag.high ||
              o.abnormalFlag == AbnormalFlag.low,
        )
        .length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeroCard(context),
            const SizedBox(height: 10),
            _buildActionGrid(context),
            if (documents.isNotEmpty) ...[
              const SizedBox(height: 10),
              _buildStatRow(documents.length, outOfRange, trends.length),
            ],
            const SizedBox(height: 10),
            _buildTrendCard(context, trends),
            _buildRecent(context, documents, observationsByDoc),
          ],
        ),
      ),
    );
  }

  /// Short hero: the brand line and the two privacy chips.
  Widget _buildHeroCard(BuildContext context) {
    final c = context.sw;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(c.radiusHero),
        border: c.isLight ? null : Border.all(color: c.heroBorder),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: c.heroGradient,
          stops: const [0.0, 0.56, 1.0],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -6,
            top: -6,
            child: Transform.scale(scale: 0.62, child: _orbit(c)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 230),
                  child: Text.rich(
                    TextSpan(
                      style: AppTypography.h1.copyWith(
                        color: c.title,
                        fontSize: 28,
                        letterSpacing: -1.4,
                      ),
                      children: [
                        const TextSpan(text: 'Your health has a '),
                        TextSpan(
                          text: 'memory.',
                          style: TextStyle(
                            color: c.heroEm,
                            fontWeight: c.isLight
                                ? FontWeight.w500
                                : FontWeight.w400,
                            background: c.heroEmUnderline == null
                                ? null
                                : (Paint()..color = c.heroEmUnderline!),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    SwChip(
                      'Records stay here',
                      icon: Icons.lock_outline_rounded,
                    ),
                    SwChip(
                      'Gemini · only with consent',
                      icon: Icons.cloud_outlined,
                      tone: PathTone.cloud,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// `.orbit`: three rings around the logo mark.
  Widget _orbit(SwaivaColors c) {
    final ring = c.isLight ? const Color(0x240B0E12) : null;
    return IgnorePointer(
      child: SizedBox(
        width: 140,
        height: 140,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ring ?? const Color(0x336FB1FF)),
              ),
            ),
            Transform.rotate(
              angle: math.pi / 4,
              child: Transform.scale(
                scaleY: 0.8,
                child: Container(
                  width: 108,
                  height: 108,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: ring ?? const Color(0x3DB6A2FF)),
                  ),
                ),
              ),
            ),
            Transform.rotate(
              angle: -35 * math.pi / 180,
              child: Transform.scale(
                scaleX: 0.7,
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: ring ?? const Color(0x526FB1FF)),
                  ),
                ),
              ),
            ),
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.isLight ? c.highlight : const Color(0x246FB1FF),
                boxShadow: c.isLight
                    ? null
                    : const [
                        BoxShadow(color: Color(0x406FB1FF), blurRadius: 30),
                      ],
              ),
              child: Center(
                child: SwaivaLogo(
                  size: 28,
                  color: c.isLight ? c.onHighlight : c.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 2x2 action grid: Add, Ask, Visit brief, Family.
  Widget _buildActionGrid(BuildContext context) {
    return SwCardGrid(
      children: [
        SwActionCard(
          key: const ValueKey('home-add-report'),
          icon: _isIngesting ? Icons.hourglass_top_rounded : Icons.add_rounded,
          label: _isIngesting ? 'Adding…' : 'Add a report',
          highlight: true,
          onTap: _isIngesting ? null : _openAddRecordSheet,
        ),
        SwActionCard(
          key: const ValueKey('home-ask'),
          icon: Icons.auto_awesome,
          label: 'Ask a question',
          onTap: () => context.go('/ask-prep'),
        ),
        SwActionCard(
          key: const ValueKey('home-visit-brief'),
          icon: Icons.assignment_outlined,
          tone: IconChipTone.violet,
          label: 'Visit brief',
          onTap: _openVisitBrief,
        ),
        const FamilyHomeCard(),
      ],
    );
  }

  Widget _buildStatRow(int reports, int outOfRange, int tracked) {
    return SwCardGrid(
      columns: 3,
      gap: 8,
      children: [
        SwStatCard(
          value: '$reports',
          label: reports == 1 ? 'Report' : 'Reports',
          onTap: () => context.go('/timeline'),
        ),
        SwStatCard(
          value: '$outOfRange',
          label: 'Out of range',
          tone: outOfRange > 0 ? SwTone.high : SwTone.neutral,
          onTap: () => context.go('/timeline'),
        ),
        SwStatCard(
          value: '$tracked',
          label: 'Tracked',
          onTap: () => context.go('/trends'),
        ),
      ],
    );
  }

  /// Featured trend: name, latest value, delta chip and sparkline.
  Widget _buildTrendCard(
    BuildContext context,
    List<BiomarkerTrendSummary> trends,
  ) {
    final c = context.sw;
    if (trends.isEmpty) {
      return SwListCard(
        icon: Icons.trending_up_rounded,
        title: 'No trends yet',
        showChevron: true,
        onTap: () => context.go('/trends'),
      );
    }

    final trend = trends.firstWhere(
      (t) => t.canonicalCode == 'CHOL_LDL' || t.canonicalCode == 'HBA1C',
      orElse: () => trends.first,
    );
    final values = trend.points
        .map((p) => p.valueNumeric ?? 0.0)
        .where((v) => v > 0)
        .toList();
    final delta = trend.percentChangeFromPrevious;
    final up = (trend.deltaFromPrevious ?? 0) > 0;
    final latest = trend.latestObservation;
    final unit = trend.unit;

    return SwTile(
      key: const ValueKey('home-trend-card'),
      onTap: () => context.go('/trends'),
      radius: c.radiusTile,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconChip(Icons.trending_up_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  trend.testName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(color: c.text),
                ),
              ),
              if (delta != null)
                SwStatusChip(
                  '${delta.abs().toStringAsFixed(1)}%',
                  icon: up
                      ? Icons.north_east_rounded
                      : Icons.south_east_rounded,
                  tone: up ? SwTone.high : SwTone.info,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              style: AppTypography.metricLarge.copyWith(color: c.title),
              children: [
                TextSpan(
                  text:
                      latest.valueNumeric?.toStringAsFixed(
                        latest.valueNumeric! % 1 == 0 ? 0 : 1,
                      ) ??
                      latest.valueText,
                ),
                if (unit != null && unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: AppTypography.metricUnit.copyWith(
                      color: c.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SparklineChart(
            values: values,
            width: double.infinity,
            height: 64,
            showGradientFill: true,
          ),
        ],
      ),
    );
  }

  /// "Recent": the three newest records.
  Widget _buildRecent(
    BuildContext context,
    List<DocumentEntry> documents,
    Map<String, List<ObservationEntry>> observationsByDoc,
  ) {
    final recent = documents.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(
          'Recent',
          trailing: recent.isEmpty
              ? null
              : TextButton(
                  onPressed: () => context.go('/timeline'),
                  child: const Text('View all'),
                ),
        ),
        if (recent.isEmpty)
          SwListCard(
            icon: Icons.folder_open_rounded,
            title: 'No records yet',
            onTap: _isIngesting ? null : _openAddRecordSheet,
            showChevron: true,
          )
        else
          for (final doc in recent) ...[
            _recordCard(context, doc, observationsByDoc[doc.id] ?? const []),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _recordCard(
    BuildContext context,
    DocumentEntry doc,
    List<ObservationEntry> observations,
  ) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      doc.reportDate ?? doc.importedAt,
    );
    final isRx = doc.docType == DocType.prescription;
    final isLab = doc.docType == DocType.labReport;
    final high = observations
        .where((o) => o.abnormalFlag == AbnormalFlag.high)
        .length;
    final low = observations
        .where((o) => o.abnormalFlag == AbnormalFlag.low)
        .length;

    final Widget? chip;
    if (doc.processingStatus == ProcessingStatus.needsReview) {
      chip = const SwStatusChip('Review', tone: SwTone.review);
    } else if (isRx) {
      chip = const SwStatusChip('Rx', tone: SwTone.info);
    } else if (high > 0) {
      chip = SwStatusChip('$high high', tone: SwTone.high);
    } else if (low > 0) {
      chip = SwStatusChip('$low low', tone: SwTone.low);
    } else if (observations.isNotEmpty) {
      chip = const SwStatusChip('In range', tone: SwTone.ok);
    } else {
      chip = null;
    }

    return SwListCard(
      icon: isRx
          ? Icons.medication_outlined
          : isLab
          ? Icons.science_outlined
          : Icons.description_outlined,
      iconTone: isRx ? IconChipTone.violet : IconChipTone.blue,
      title: doc.title,
      meta: DateFormat('d MMM yyyy').format(date),
      trailing: chip,
      onTap: () => context.push(
        '/provenance-viewer',
        extra: {'documentId': doc.id, 'initialPage': 1},
      ),
    );
  }
}
