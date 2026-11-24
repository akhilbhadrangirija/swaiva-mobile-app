import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/dashed_rrect_painter.dart';
import '../../../shared/widgets/paper_card.dart';
import '../../../shared/widgets/sparkline_chart.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/swaiva_logo.dart';
import '../../trends/domain/trend_calculator.dart';
import '../../vault/presentation/document_ingestion_service.dart';
import '../../family/presentation/family_home_card.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';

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

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(documentListProvider);
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);

    // Compute longitudinal observations
    final allObservations = documents
        .expand((d) => db.getObservationsForDocument(d.id, profileId: profileId))
        .toList();
    final trends = TrendCalculator.computeTrends(allObservations, minCount: 2);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Hero Card: "Your health has a memory."
            _buildHeroCard(context),
            const SizedBox(height: 10),
            // Pairing demo: pair status and family alerts.
            const FamilyHomeCard(),
            const SizedBox(height: 10),

            // 2. Import Card: "Add a report"
            _buildImportCard(context),
            const SizedBox(height: 10),

            // 3. Ask Card: "Ask your health history"
            _buildAskCard(context),
            const SizedBox(height: 10),

            // 4. Paper Card: "The shape of change - Your health story"
            _buildHealthStoryCard(context, trends, allObservations),
            const SizedBox(height: 10),

            // 5. Paper Card: "Recently connected - Health timeline"
            _buildRecentTimelineCard(context, documents, db),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 250),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0x218FC5FF), width: 1),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF101923), Color(0xFF0D1721), Color(0xFF10233A)],
          stops: [0.0, 0.56, 1.0],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Background radial glow
          Positioned(
            right: -30,
            top: -30,
            child: Container(
              width: 200,
              height: 200,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Color(0x336FB1FF),
                    Color(0x0DB6A2FF),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.5, 0.7],
                ),
              ),
            ),
          ),

          // Planetary Orbit Graphic with Center Logo
          Positioned(
            right: -16,
            bottom: -11,
            child: SizedBox(
              width: 157,
              height: 157,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 157,
                    height: 157,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0x336FB1FF),
                        width: 1,
                      ),
                    ),
                  ),
                  Transform.rotate(
                    angle: 45 * 3.14159 / 180,
                    child: Container(
                      width: 120,
                      height: 96,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(60),
                        border: Border.all(
                          color: const Color(0x3DB6A2FF),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                  Transform.rotate(
                    angle: -35 * 3.14159 / 180,
                    child: Container(
                      width: 85,
                      height: 110,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(55),
                        border: Border.all(
                          color: const Color(0x526FB1FF),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 54,
                    height: 54,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0x246FB1FF),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x406FB1FF),
                          blurRadius: 30,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Center(
                      child: SwaivaLogo(size: 30, color: AppColors.blue),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Hero Copy
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'YOUR PRIVATE HEALTH MEMORY',
                  style: AppTypography.eyebrow,
                ),
                const SizedBox(height: 12),
                RichText(
                  text: const TextSpan(
                    style: AppTypography.h1,
                    children: [
                      TextSpan(text: 'Your health has a '),
                      TextSpan(
                        text: 'memory.',
                        style: TextStyle(
                          color: Color(0xFF89C6FF),
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const SizedBox(
                  width: 250,
                  child: Text(
                    'Records become one connected story, kept private on your device.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      height: 1.5,
                      color: AppColors.softText,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                // Privacy Chip
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 13,
                      color: Color(0xFF8CA0B1),
                    ),
                    SizedBox(width: 7),
                    Text(
                      'On-device by default',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF8CA0B1),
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

  Widget _buildImportCard(BuildContext context) {
    return CustomPaint(
      painter: const DashedRRectPainter.primary(
        strokeWidth: 1.2,
        dashWidth: 6,
        dashSpace: 4,
        borderRadius: 22,
      ),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0x12B4D7FF), // subtle primary tint
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: _isIngesting ? null : _openAddRecordSheet,
              borderRadius: BorderRadius.circular(12),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add a report',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.bright,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Lab PDFs, prescriptions, discharge notes · encrypted on arrival',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      color: Color(0xFF71899C),
                    ),
                  ),
                ],
              ),
            ),
            if (_isIngesting) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x1FB4D7FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.blue),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.blue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _ingestStatus.isNotEmpty
                            ? _ingestStatus
                            : 'Processing document…',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.bright,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isIngesting ? null : _handleScan,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      disabledBackgroundColor: Colors.transparent,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: Ink(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        gradient: _isIngesting
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  AppColors.blue.withValues(alpha: 0.4),
                                  const Color(0xFF8FB9F5)
                                      .withValues(alpha: 0.4),
                                ],
                              )
                            : const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [AppColors.blue, Color(0xFF8FB9F5)],
                              ),
                        boxShadow: _isIngesting
                            ? null
                            : const [
                                BoxShadow(
                                  color: Color(0x336FB1FF),
                                  blurRadius: 16,
                                  offset: Offset(0, 4),
                                ),
                              ],
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.camera_alt_outlined,
                              size: 15,
                              color: _isIngesting
                                  ? AppColors.ink.withValues(alpha: 0.4)
                                  : AppColors.ink,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'Scan report',
                              style: TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _isIngesting
                                    ? AppColors.ink.withValues(alpha: 0.4)
                                    : AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isIngesting ? null : _handleUpload,
                    icon: const Icon(Icons.upload_file_outlined, size: 15),
                    label: const Text('Upload PDF/image'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0x0AFFFFFF),
                      foregroundColor: AppColors.bright,
                      disabledForegroundColor:
                          AppColors.bright.withValues(alpha: 0.4),
                      side: const BorderSide(color: Color(0x33CADDEF)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAskCard(BuildContext context) {
    return GestureDetector(
      onTap: () => context.go('/ask-prep'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x21CADDEF)),
          gradient: const LinearGradient(
            colors: [Color(0x80274A68), Color(0x73182B3D)],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF27578E), Color(0xFF55497E)],
                ),
              ),
              child: const Center(
                child: Icon(
                  Icons.auto_awesome,
                  color: Color(0xFFD8CCFF),
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 13),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ask your health history',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.bright,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Every answer links to original evidence',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      color: Color(0xFF71899C),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_rounded,
              color: AppColors.muted,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHealthStoryCard(
    BuildContext context,
    List<BiomarkerTrendSummary> trends,
    List<ObservationEntry> allObservations,
  ) {
    // If no trends exist yet
    if (trends.isEmpty) {
      return PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'THE SHAPE OF CHANGE',
                      style: AppTypography.eyebrowDark,
                    ),
                    SizedBox(height: 5),
                    Text('Your health story', style: AppTypography.h2),
                  ],
                ),
                IconButton(
                  icon: const Icon(
                    Icons.north_east,
                    size: 18,
                    color: AppColors.accent,
                  ),
                  onPressed: () => context.go('/trends'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0x261F3447),
                  style: BorderStyle.solid,
                ),
              ),
              child: const Center(
                child: Text(
                  'Add a lipid or blood report to see how your biomarkers change over time.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 14,
                    color: AppColors.paperBody,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Pick primary featured trend (e.g. LDL or first out-of-range trend)
    final trend = trends.firstWhere(
      (BiomarkerTrendSummary t) =>
          t.canonicalCode == 'LDL' || t.canonicalCode == 'HBA1C',
      orElse: () => trends.first,
    );

    final values = trend.points
        .map((ObservationEntry p) => p.valueNumeric ?? 0.0)
        .where((double v) => v > 0)
        .toList();

    final isDeltaNegative = (trend.deltaFromPrevious ?? 0) < 0;
    final deltaPctText = trend.percentChangeFromPrevious != null
        ? '${isDeltaNegative ? "↘" : "↗"} ${trend.percentChangeFromPrevious!.abs().toStringAsFixed(1)}%'
        : 'TRENDING';

    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('THE SHAPE OF CHANGE', style: AppTypography.eyebrowDark),
                  SizedBox(height: 5),
                  Text('Your health story', style: AppTypography.h2),
                ],
              ),
              GestureDetector(
                onTap: () => context.go('/trends'),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Text(
                    '↗',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Metric
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trend.canonicalCode,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      color: AppColors.paperBody,
                    ),
                  ),
                  const SizedBox(height: 2),
                  RichText(
                    text: TextSpan(
                      style: AppTypography.metricLarge,
                      children: [
                        TextSpan(
                          text:
                              trend.latestObservation.valueNumeric
                                  ?.toStringAsFixed(1) ??
                              trend.latestObservation.valueText,
                        ),
                        TextSpan(
                          text: ' ${trend.unit}',
                          style: AppTypography.metricUnit,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0x2B6FB1FF), // rgba(111, 177, 255, 0.17)
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  deltaPctText,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Chart
          SparklineChart(
            values: values,
            width: double.infinity,
            height: 80,
            showGradientFill: true,
          ),
          const SizedBox(height: 10),

          // Range selector buttons (3M, 6M, 1Y)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [3, 6, 12].map((m) {
              final isSelected = _storyMonths == m;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: GestureDetector(
                  onTap: () => setState(() => _storyMonths = m),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.paperStrong
                          : const Color(0x0F1F3447),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Text(
                      m == 12 ? '1Y' : '${m}M',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 8,
                        fontWeight: FontWeight.w500,
                        color: isSelected
                            ? Colors.white
                            : const Color(0xFF6C8395),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          // Insight Button
          GestureDetector(
            onTap: () => context.go('/trends'),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0x2EB4D7FF), // rgba(180, 215, 255, 0.18)
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x263479B9)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 29,
                    height: 29,
                    decoration: BoxDecoration(
                      color: const Color(0x386FB1FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.auto_awesome,
                        color: AppColors.accent,
                        size: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Worth reviewing',
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.paperStrong,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${trend.canonicalCode} changed by ${trend.deltaFromPrevious?.abs().toStringAsFixed(1) ?? ""} ${trend.unit} vs previous test.',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 12,
                            color: AppColors.paperBody,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${trend.points.length} SOURCES',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 7.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTimelineCard(
    BuildContext context,
    List<DocumentEntry> documents,
    dynamic db,
  ) {
    final recentDocs = documents.take(3).toList();
    final monthFormat = DateFormat('MMM');

    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('RECENTLY CONNECTED', style: AppTypography.eyebrowDark),
                  SizedBox(height: 5),
                  Text('Health timeline', style: AppTypography.h2),
                ],
              ),
              GestureDetector(
                onTap: () => context.go('/timeline'),
                child: const Text(
                  'View all',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (recentDocs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Your vault is empty. Scan or upload a report to start your timeline.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 14,
                    color: AppColors.paperBody,
                  ),
                ),
              ),
            )
          else
            ...recentDocs.map((doc) {
              final date = doc.reportDate != null
                  ? DateTime.fromMillisecondsSinceEpoch(doc.reportDate!)
                  : DateTime.fromMillisecondsSinceEpoch(doc.importedAt);
              final dayStr = DateFormat('dd').format(date);
              final monthStr = monthFormat.format(date).toUpperCase();

              final isRx = doc.docType == DocType.prescription;
              final isLab = doc.docType == DocType.labReport;

              return InkWell(
                onTap: () {
                  context.push(
                    '/provenance-viewer',
                    extra: {'documentId': doc.id, 'initialPage': 1},
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0x171F3447), width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Date Box
                      SizedBox(
                        width: 28,
                        child: Column(
                          children: [
                            Text(
                              monthStr,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 7,
                                color: Color(0xFF869AA9),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dayStr,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontMono,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.paperBody,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Document Icon Box
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: isRx
                              ? const Color(0x38B6A2FF)
                              : const Color(0x336FB1FF),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Center(
                          child: Icon(
                            isRx
                                ? Icons.medication_outlined
                                : isLab
                                ? Icons.science_outlined
                                : Icons.description_outlined,
                            size: 16,
                            color: isRx
                                ? const Color(0xFF6F59A0)
                                : AppColors.accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Title & Subtitle
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.paperStrong,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              doc.providerName ?? 'Clinical Document',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Status or Flag Badge
                      if (doc.processingStatus == ProcessingStatus.needsReview)
                        const SwaivaBadge(
                          text: 'REVIEW',
                          type: BadgeType.review,
                        )
                      else
                        Text(
                          doc.docType.name.toUpperCase(),
                          style: const TextStyle(
                            fontFamily: AppTypography.fontMono,
                            fontSize: 8,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF3C586C),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
