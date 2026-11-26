import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../family/domain/alert_service.dart';
import '../../family/domain/family_alert.dart';
import '../../family/data/family_local_store.dart';
import '../../family/presentation/family_providers.dart';
import '../../records/presentation/widgets/hero_glow.dart';
import '../../records/presentation/widgets/profile_card.dart';
import '../../records/presentation/widgets/recent_records_card.dart';
import '../../../shared/widgets/sparkline_chart.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../trends/domain/trend_calculator.dart';
import '../../vault/presentation/document_ingestion_service.dart';
import '../../family/presentation/family_home_card.dart';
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
  int _range = 2; // 0 = 6M, 1 = 1Y, 2 = All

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
    final snap = ref.watch(ownerSnapshotProvider);
    final pair = ref.watch(familyPairProvider);
    final inbox = ref.watch(familyInboxProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const HeroGlow(),
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SubviewHeader(
                  eyebrow: 'Welcome back to your',
                  title: 'Health Memory',
                ),
                SectionHead(
                  'Your records',
                  trailing: SwPillButton(
                    'View All',
                    key: const ValueKey('home-records-view-all'),
                    onTap: () => context.go('/records'),
                  ),
                ),
                const OwnerProfileCard(showDetails: true),
                const SizedBox(height: 12),
                const FamilyHomeCard(),
                if (inbox.isNotEmpty) ...[
                  SectionHead(
                    'Family alerts',
                    trailing: SwPillButton(
                      'View All',
                      onTap: () => context.push('/family'),
                    ),
                  ),
                  _FamilyAlertRow(
                    entry: _latest(inbox),
                    inbox: inbox,
                    pair: pair,
                  ),
                ],
                const SectionHead('Quick actions'),
                _buildActionGrid(context),
                const SectionHead('Your health history'),
                FilterPills(
                  labels: const ['6M', '1Y', 'All'],
                  selected: _range,
                  onSelected: (i) => setState(() => _range = i),
                ),
                const SizedBox(height: 14),
                _buildTrendCard(context, snap.trends),
                SectionHead(
                  'Recent',
                  trailing: snap.documents.isEmpty
                      ? null
                      : SwPillButton(
                          'View All',
                          onTap: () => context.go('/timeline'),
                        ),
                ),
                if (snap.documents.isEmpty)
                  SwListCard(
                    icon: Icons.folder_open_rounded,
                    title: 'No records yet',
                    onTap: _isIngesting ? null : _openAddRecordSheet,
                    showChevron: true,
                  )
                else
                  RecentRecordsCard(
                    documents: snap.documents,
                    observationsByDoc: snap.observationsByDoc,
                  ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 14,
                      color: context.sw.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Your records stay on this phone.',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.sw.textMuted,
                      ),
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

  static InboxEntry _latest(List<InboxEntry> inbox) =>
      inbox.reduce((a, b) => a.receivedAt >= b.receivedAt ? a : b);

  /// Three quick actions: Add Report, Visit Brief, Ask AI.
  Widget _buildActionGrid(BuildContext context) {
    return SwCardGrid(
      columns: 3,
      gap: 12,
      children: [
        SwActionCard(
          key: const ValueKey('home-add-report'),
          icon: _isIngesting ? Icons.hourglass_top_rounded : Icons.add_rounded,
          label: _isIngesting ? 'Adding…' : 'Add Report',
          onTap: _isIngesting ? null : _openAddRecordSheet,
        ),
        SwActionCard(
          key: const ValueKey('home-visit-brief'),
          icon: Icons.assignment_outlined,
          label: 'Visit Brief',
          onTap: _openVisitBrief,
        ),
        SwActionCard(
          key: const ValueKey('home-ask'),
          icon: Icons.auto_awesome,
          label: 'Ask AI',
          onTap: () => context.go('/ask-prep'),
        ),
      ],
    );
  }

  static String _num(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 1);

  /// One sentence from the readings and the range printed on the report.
  static String _summary(
    BiomarkerTrendSummary trend,
    List<ObservationEntry> pts,
  ) {
    final parts = <String>[];
    final flag = trend.latestObservation.abnormalFlag;
    final lo = trend.refLow, hi = trend.refHigh;
    if (lo != null && hi != null) {
      final range = '(${_num(lo)} – ${_num(hi)})';
      if (flag == AbnormalFlag.high) {
        parts.add('Above the range printed on the report $range.');
      } else if (flag == AbnormalFlag.low) {
        parts.add('Below the range printed on the report $range.');
      } else {
        parts.add('Within the range printed on the report $range.');
      }
    }
    final nums = [
      for (final p in pts)
        if (p.valueNumeric != null) p.valueNumeric!,
    ];
    if (nums.length >= 2) {
      final shown = nums.length <= 4 ? nums : [nums.first, nums.last];
      final unit = (trend.unit ?? '').isEmpty ? '' : ' ${trend.unit}';
      parts.add(
        '${shown.map(_num).join(' → ')}$unit across ${nums.length} reports.',
      );
    }
    return parts.join(' ');
  }

  /// Featured trend: name, latest value, delta chip, line and summary.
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
    final now = DateTime.now();
    final cutoff = switch (_range) {
      0 => now.subtract(const Duration(days: 183)),
      1 => now.subtract(const Duration(days: 365)),
      _ => null,
    };
    DateTime at(ObservationEntry p) =>
        DateTime.fromMillisecondsSinceEpoch(p.observedAt);
    final pts = trend.points
        .where((p) => cutoff == null || at(p).isAfter(cutoff))
        .toList();
    final values = pts
        .map((p) => p.valueNumeric ?? 0.0)
        .where((v) => v > 0)
        .toList();
    final enough = values.length >= 2;
    final delta = trend.percentChangeFromPrevious;
    final up = (trend.deltaFromPrevious ?? 0) > 0;
    final latest = trend.latestObservation;
    final unit = trend.unit;
    final high = latest.abnormalFlag == AbnormalFlag.high;
    final fmt = DateFormat("MMM ''yy");

    return SwCard(
      key: const ValueKey('home-trend-card'),
      onTap: () => context.go('/trends'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trend.testName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardSub.copyWith(
                        fontWeight: FontWeight.w500,
                        color: c.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        style: AppTypography.metricLarge.copyWith(
                          color: c.title,
                        ),
                        children: [
                          TextSpan(
                            text: latest.valueNumeric == null
                                ? latest.valueText
                                : _num(latest.valueNumeric!),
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
                  ],
                ),
              ),
              if (delta != null)
                SwStatusChip(
                  '${delta.abs().toStringAsFixed(1)}%',
                  icon: up
                      ? Icons.north_east_rounded
                      : Icons.south_east_rounded,
                  tone: up && high
                      ? SwTone.high
                      : (up ? SwTone.neutral : SwTone.info),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (enough) ...[
            SparklineChart(
              values: values,
              width: double.infinity,
              height: 120,
              showGradientFill: true,
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final d in [
                  at(pts.first),
                  at(pts.first)
                      .add(at(pts.last).difference(at(pts.first)) ~/ 2),
                  at(pts.last),
                ])
                  Text(
                    fmt.format(d),
                    style: AppTypography.cardSub.copyWith(color: c.textMuted),
                  ),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Not enough readings in this range.',
                  style: AppTypography.cardSub.copyWith(color: c.textMuted),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            _summary(trend, enough ? pts : trend.points),
            style: TextStyle(fontSize: 12, height: 1.4, color: c.textSoft),
          ),
        ],
      ),
    );
  }
}

/// The newest family alert: test and direction only, never a value.
class _FamilyAlertRow extends StatelessWidget {
  final InboxEntry entry;
  final List<InboxEntry> inbox;
  final LocalPair? pair;
  const _FamilyAlertRow({
    required this.entry,
    required this.inbox,
    required this.pair,
  });

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final unread = inbox.where((e) => !e.isRead).length;
    final name = pair?.displayName ?? 'Your family member';
    final String title;
    if (entry.items.length == 1) {
      final item = entry.items.single;
      final dir = item.direction == AlertDirection.above ? 'above' : 'below';
      title = '${_cap(AlertService.testPhrase(item.test))} is $dir range';
    } else {
      title = '${entry.items.length} tests out of range';
    }
    return SwCard(
      key: const ValueKey('home-family-alert'),
      borderColor: c.familyBorder,
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/family'),
      child: Row(
        children: [
          const IconChip(
            Icons.notifications_active_outlined,
            tone: IconChipTone.indigo,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(color: c.text),
                ),
                Text(
                  "From $name's phone · ${_cap(entry.reportLabel)} · "
                  '${entry.relativeDate}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardSub.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          if (unread > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: c.familyBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$unread new',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: c.familyFg,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
