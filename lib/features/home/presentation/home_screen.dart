import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/dashed_rrect_painter.dart';
import '../../../shared/widgets/paper_card.dart';
import '../../../shared/widgets/sparkline_chart.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_logo.dart';
import '../../trends/domain/trend_calculator.dart';
import '../../vault/presentation/document_ingestion_service.dart';
import '../../family/presentation/family_home_card.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../../qa/presentation/visit_brief_request.dart';

/// Primary Destination: Home View matching the Swaiva HTML reference design.
class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onScanTap;
  final VoidCallback? onUploadTap;

  const HomeScreen({super.key, this.onScanTap, this.onUploadTap});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _storyMonths = 12;
  bool _isIngesting = false;
  String _ingestStatus = '';

  Future<void> _handleScan() async {
    if (widget.onScanTap != null) {
      widget.onScanTap!();
      return;
    }
    setState(() {
      _isIngesting = true;
      _ingestStatus = 'Opening scanner…';
    });
    try {
      final count = await DocumentIngestionService.scanDocument(
        context: context,
        ref: ref,
        onProgress: (status) {
          if (mounted) setState(() => _ingestStatus = status);
        },
      );
      if (count != null && mounted) {
        context.go('/timeline');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isIngesting = false;
          _ingestStatus = '';
        });
      }
    }
  }

  Future<void> _handleUpload() async {
    if (widget.onUploadTap != null) {
      widget.onUploadTap!();
      return;
    }
    setState(() {
      _isIngesting = true;
      _ingestStatus = 'Selecting files…';
    });
    try {
      final count = await DocumentIngestionService.pickFiles(
        context: context,
        ref: ref,
        onProgress: (status) {
          if (mounted) setState(() => _ingestStatus = status);
        },
      );
      if (count != null && mounted) {
        context.go('/timeline');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isIngesting = false;
          _ingestStatus = '';
        });
      }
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

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeroCard(context),
            _buildQuickActions(context),
            _buildAskCard(context),
            const FamilyHomeCard(),
            _buildHealthStoryCard(context, trends),
            _buildRecentTimelineCard(context, documents, observationsByDoc),
          ],
        ),
      ),
    );
  }

  /// `.hero`: eyebrow, title with the highlighted word, lede, privacy chips
  /// and the orbit mark.
  Widget _buildHeroCard(BuildContext context) {
    final c = context.sw;
    return Container(
      constraints: const BoxConstraints(minHeight: 200),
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
            right: c.isLight ? -30 : -40,
            top: c.isLight ? -30 : -40,
            child: IgnorePointer(
              child: Container(
                width: c.isLight ? 180 : 220,
                height: c.isLight ? 180 : 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      c.heroGlow,
                      c.heroGlow.withValues(alpha: 0.04),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 0.7],
                  ),
                ),
              ),
            ),
          ),
          Positioned(right: -18, bottom: -14, child: _orbit(c)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow(
                  'Your private health memory',
                  color: c.isLight ? c.textSoft : null,
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Text.rich(
                    TextSpan(
                      style: AppTypography.h1.copyWith(
                        color: c.title,
                        fontSize: c.isLight ? 36 : 32,
                        letterSpacing: c.isLight ? -1.8 : -1.76,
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
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 210),
                  child: Text(
                    'Records become one connected story, kept on this phone.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.55,
                      color: c.textSoft,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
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
                    border: Border.all(
                      color: ring ?? const Color(0x3DB6A2FF),
                    ),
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
                    border: Border.all(
                      color: ring ?? const Color(0x526FB1FF),
                    ),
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

  /// `.quick`: "Add a report" and "Visit brief" tiles.
  Widget _buildQuickActions(BuildContext context) {
    final c = context.sw;
    Widget copy(String title, String sub, {Color? color}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.cardTitle.copyWith(color: color ?? c.text),
        ),
        const SizedBox(height: 2),
        Text(
          sub,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: color ?? (c.isLight ? c.textSoft : c.textMuted),
          ),
        ),
      ],
    );
    final minHeight = c.isLight ? 130.0 : 0.0;
    final gap = c.isLight ? 10.0 : 9.0;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SwAddTile(
                key: const ValueKey('home-add-report'),
                onTap: _isIngesting ? null : _openAddRecordSheet,
                padding: EdgeInsets.all(c.isLight ? 16 : 14),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _isIngesting
                          ? SizedBox(
                              width: c.isLight ? 44 : 36,
                              height: c.isLight ? 44 : 36,
                              child: Padding(
                                padding: const EdgeInsets.all(9),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: c.isLight ? c.onHighlight : c.primary,
                                ),
                              ),
                            )
                          : const IconChip(Icons.add_rounded),
                      SizedBox(height: c.isLight ? 12 : 9),
                      copy(
                        'Add a report',
                        _isIngesting
                            ? (_ingestStatus.isNotEmpty
                                  ? _ingestStatus
                                  : 'Processing document…')
                            : 'To your records · photo or PDF',
                        color: c.isLight ? c.onHighlight : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(width: gap),
            Expanded(
              child: SwTile(
                key: const ValueKey('home-visit-brief'),
                onTap: _openVisitBrief,
                radius: c.radiusTile,
                color: c.isLight ? c.tile : null,
                padding: EdgeInsets.all(c.isLight ? 16 : 14),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const IconChip(
                        Icons.assignment_outlined,
                        tone: IconChipTone.violet,
                      ),
                      SizedBox(height: c.isLight ? 12 : 9),
                      copy('Visit brief', '1-page PDF to share with the doctor'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// `.ask-card`: entry to Ask.
  Widget _buildAskCard(BuildContext context) {
    final c = context.sw;
    final r = BorderRadius.circular(c.isLight ? 28 : 20);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: r,
            color: c.isLight ? c.surface : null,
            border: c.isLight ? null : Border.all(color: c.line),
            gradient: c.isLight
                ? null
                : const LinearGradient(
                    colors: [Color(0x80274A68), Color(0x73182B3D)],
                  ),
          ),
          child: InkWell(
            borderRadius: r,
            onTap: () => context.go('/ask-prep'),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: c.isLight ? 14 : 13,
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: c.isLight ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius: c.isLight
                          ? null
                          : BorderRadius.circular(14),
                      color: c.isLight ? c.primary : null,
                      gradient: c.isLight
                          ? null
                          : const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF27578E), Color(0xFF55497E)],
                            ),
                    ),
                    child: Icon(
                      Icons.auto_awesome,
                      size: 20,
                      color: c.isLight ? c.highlight : const Color(0xFFD8CCFF),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ask your health history',
                          style: AppTypography.cardTitle.copyWith(
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Every answer cites the report it came from',
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: c.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _paperHeader(
    BuildContext context, {
    required String eyebrow,
    required String title,
    required Widget action,
  }) {
    final c = context.sw;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Eyebrow(eyebrow, onPaper: true),
              const SizedBox(height: 5),
              Text(title, style: AppTypography.h2.copyWith(color: c.paperStrong)),
            ],
          ),
        ),
        action,
      ],
    );
  }

  /// `.paper` "The shape of change": featured trend, chart and insight.
  Widget _buildHealthStoryCard(
    BuildContext context,
    List<BiomarkerTrendSummary> trends,
  ) {
    final c = context.sw;
    final openTrends = IconButton(
      tooltip: 'Open trends',
      icon: Icon(Icons.trending_up_rounded, size: 20, color: c.paperAccent),
      onPressed: () => context.go('/trends'),
    );

    if (trends.isEmpty) {
      return PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _paperHeader(
              context,
              eyebrow: 'The shape of change',
              title: 'Your health story',
              action: openTrends,
            ),
            const SizedBox(height: 12),
            CustomPaint(
              painter: DashedRRectPainter(
                color: c.paperStrong.withValues(alpha: 0.25),
                borderRadius: 16,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Add two reports with the same test to see how it changes '
                  'over time.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: c.paperBody,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final trend = trends.firstWhere(
      (t) => t.canonicalCode == 'CHOL_LDL' || t.canonicalCode == 'HBA1C',
      orElse: () => trends.first,
    );
    final cutoff = DateTime.now().subtract(Duration(days: _storyMonths * 31));
    final windowed = trend.points
        .where(
          (p) =>
              DateTime.fromMillisecondsSinceEpoch(p.observedAt).isAfter(cutoff),
        )
        .toList();
    final points = windowed.length >= 2 ? windowed : trend.points;
    final values = points
        .map((p) => p.valueNumeric ?? 0.0)
        .where((v) => v > 0)
        .toList();

    final delta = trend.percentChangeFromPrevious;
    final up = (trend.deltaFromPrevious ?? 0) > 0;
    final deltaText = delta == null
        ? 'Trend'
        : '${up ? '↗' : '↘'} ${delta.abs().toStringAsFixed(1)}%';
    final latest = trend.latestObservation;

    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _paperHeader(
            context,
            eyebrow: 'The shape of change',
            title: 'Your health story',
            action: openTrends,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trend.testName,
                      style: TextStyle(fontSize: 12, color: c.paperBody),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        style: AppTypography.metricLarge.copyWith(
                          color: c.paperStrong,
                        ),
                        children: [
                          TextSpan(
                            text:
                                latest.valueNumeric?.toStringAsFixed(
                                  latest.valueNumeric! % 1 == 0 ? 0 : 1,
                                ) ??
                                latest.valueText,
                          ),
                          TextSpan(
                            text: ' ${trend.unit}',
                            style: AppTypography.metricUnit.copyWith(
                              color: c.paperMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: up ? c.highBg : c.infoBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  deltaText,
                  style: AppTypography.chip.copyWith(
                    color: up ? c.paperHighFg : c.paperAccent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SparklineChart(
            values: values,
            width: double.infinity,
            height: 84,
            showGradientFill: true,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final m in const [3, 6, 12])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _rangePill(context, m),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(
                color: c.paperTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.go('/trends'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 29,
                        height: 29,
                        decoration: BoxDecoration(
                          color: c.isLight
                              ? c.surface
                              : const Color(0x386FB1FF),
                          shape: c.isLight
                              ? BoxShape.circle
                              : BoxShape.rectangle,
                          borderRadius: c.isLight
                              ? null
                              : BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.auto_awesome,
                          size: 14,
                          color: c.isLight ? c.paperStrong : c.paperAccent,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Worth reviewing',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: c.paperStrong,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '${trend.testName} changed by '
                              '${trend.deltaFromPrevious?.abs().toStringAsFixed(1) ?? ''} '
                              '${trend.unit} since the previous test.',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: c.paperBody,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SwaivaBadge(
                        text: '${trend.points.length} SOURCES',
                        type: BadgeType.blue,
                        onPaper: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rangePill(BuildContext context, int months) {
    final c = context.sw;
    final selected = _storyMonths == months;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => setState(() => _storyMonths = months),
        child: Container(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 32),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? c.paperStrong : c.paperTint,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Text(
            months == 12 ? '1Y' : '${months}M',
            style: AppTypography.chip.copyWith(
              color: selected ? c.paper : c.paperBody,
            ),
          ),
        ),
      ),
    );
  }

  /// `.paper` "Recently added": the three newest records.
  Widget _buildRecentTimelineCard(
    BuildContext context,
    List<DocumentEntry> documents,
    Map<String, List<ObservationEntry>> observationsByDoc,
  ) {
    final c = context.sw;
    final recent = documents.take(3).toList();

    return PaperCard(
      margin: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _paperHeader(
            context,
            eyebrow: 'Recently added',
            title: 'Your timeline',
            action: TextButton(
              onPressed: () => context.go('/timeline'),
              style: TextButton.styleFrom(foregroundColor: c.paperAccent),
              child: const Text('View all'),
            ),
          ),
          const SizedBox(height: 8),
          if (recent.isEmpty)
            CustomPaint(
              painter: DashedRRectPainter(
                color: c.paperStrong.withValues(alpha: 0.25),
                borderRadius: 16,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Nothing here yet. Add a report to start your timeline.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: c.paperBody,
                  ),
                ),
              ),
            )
          else
            for (final doc in recent)
              _recordRow(context, doc, observationsByDoc[doc.id] ?? const []),
        ],
      ),
    );
  }

  /// `.record`: date, icon, title and provider, and a flag badge.
  Widget _recordRow(
    BuildContext context,
    DocumentEntry doc,
    List<ObservationEntry> observations,
  ) {
    final c = context.sw;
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

    final Widget badge;
    if (doc.processingStatus == ProcessingStatus.needsReview) {
      badge = const SwaivaBadge(
        text: 'REVIEW',
        type: BadgeType.review,
        onPaper: true,
      );
    } else if (isRx) {
      badge = const SwaivaBadge(
        text: 'PRESCRIPTION',
        type: BadgeType.blue,
        onPaper: true,
      );
    } else if (high > 0) {
      badge = SwaivaBadge(
        text: '$high HIGH',
        type: BadgeType.high,
        onPaper: true,
      );
    } else if (low > 0) {
      badge = SwaivaBadge(text: '$low LOW', type: BadgeType.low, onPaper: true);
    } else if (observations.isNotEmpty) {
      badge = const SwaivaBadge(
        text: 'IN RANGE',
        type: BadgeType.ok,
        onPaper: true,
      );
    } else {
      badge = const SizedBox.shrink();
    }

    return InkWell(
      onTap: () => context.push(
        '/provenance-viewer',
        extra: {'documentId': doc.id, 'initialPage': 1},
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.paperLine)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Column(
                children: [
                  Text(
                    DateFormat('MMM').format(date).toUpperCase(),
                    style: AppTypography.eyebrow.copyWith(
                      fontSize: 11,
                      letterSpacing: 0.6,
                      color: c.paperMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd').format(date),
                    style: TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: c.paperBody,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.isLight
                    ? (isRx ? c.lowBg : c.paperTint)
                    : (isRx
                          ? const Color(0x38B6A2FF)
                          : const Color(0x336FB1FF)),
                shape: c.isLight ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: c.isLight ? null : BorderRadius.circular(11),
              ),
              child: Icon(
                isRx
                    ? Icons.medication_outlined
                    : isLab
                    ? Icons.science_outlined
                    : Icons.description_outlined,
                size: 17,
                color: isRx ? c.paperLowFg : c.paperAccent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    doc.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: c.paperStrong,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    doc.providerName ?? 'Clinical document',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: c.paperMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            badge,
          ],
        ),
      ),
    );
  }
}
