import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/paper_card.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/swaiva_logo.dart';
import '../../vault/presentation/vault_providers.dart';

/// Interactive onboarding introduction to Swaiva's core pillars:
/// 1. Records stay on this phone
/// 2. Source Provenance & Document Verification
/// 3. Longitudinal Trends & Deterministic Arithmetic
/// 4. Cited Q&A & Doctor Visit Preparation
class OnboardingScreen extends ConsumerStatefulWidget {
  final VoidCallback? onComplete;

  const OnboardingScreen({super.key, this.onComplete});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isLoading = false;

  final int _totalPages = 4;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding({bool loadSampleData = false}) async {
    setState(() => _isLoading = true);
    try {
      final db = ref.read(databaseProvider);
      db.setSetting('has_completed_onboarding', 'true');

      if (loadSampleData) {
        await ref.read(documentListProvider.notifier).seedDemoData();
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        if (widget.onComplete != null) {
          widget.onComplete!();
        } else {
          try {
            context.go('/timeline');
          } catch (_) {}
        }
      }
    }
  }

  void _nextPage() {
    if (_currentPage < _totalPages - 1) {
      _pageController.animateToPage(
        _currentPage + 1,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final isLastPage = _currentPage == _totalPages - 1;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: isLastPage
                      ? null
                      : TextButton(
                          onPressed: () => _completeOnboarding(),
                          style: TextButton.styleFrom(
                            foregroundColor: c.textMuted,
                            minimumSize: const Size(44, 44),
                          ),
                          child: const Text(
                            'Skip',
                            style: TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (page) => setState(() => _currentPage = page),
                children: [
                  _buildVaultSlide(c),
                  _buildProvenanceSlide(c),
                  _buildTrendsSlide(c),
                  _buildQaAndPrepSlide(c),
                ],
              ),
            ),
            _buildBottomControls(c),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Slide 1: records stay on this phone (the `.hero` card)
  // ---------------------------------------------------------------------------
  Widget _buildVaultSlide(SwaivaColors c) {
    return _slide(
      c,
      eyebrow: 'PRIVATE',
      title: 'Stays on\nyour phone',
      titleHighlight: 'your phone',
      visual: Container(
        height: 190,
        width: double.infinity,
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
          alignment: Alignment.center,
          children: [
            IgnorePointer(
              child: Container(
                width: 220,
                height: 220,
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
            _orbit(c),
          ],
        ),
      ),
      chips: const [
        ('AES-256 vault', Icons.shield_outlined, PathTone.local),
        ('On this phone', Icons.smartphone_rounded, PathTone.local),
        ('Biometric lock', Icons.fingerprint_rounded, PathTone.neutral),
      ],
    );
  }

  /// `.orbit`: three rings around the logo mark (as on Home).
  Widget _orbit(SwaivaColors c) {
    // Fixed decoration from the design (orbit rings), as on Home.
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

  // ---------------------------------------------------------------------------
  // Slide 2: every value cited
  // ---------------------------------------------------------------------------
  Widget _buildProvenanceSlide(SwaivaColors c) {
    return _slide(
      c,
      eyebrow: 'SOURCE',
      title: 'Every value\ncited',
      titleHighlight: 'cited',
      visual: SwTile(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.description_outlined, size: 14, color: c.textSoft),
                const SizedBox(width: 6),
                const Expanded(child: Eyebrow('LAB REPORT · PAGE 1')),
                const SizedBox(width: 8),
                const SwaivaBadge(text: 'CITED', type: BadgeType.ok),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceSub,
                borderRadius: BorderRadius.circular(c.radiusTile),
                border: Border.all(color: c.primary, width: 1.5),
              ),
              child: Row(
                children: [
                  const IconChip(Icons.crop_free_rounded, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'HbA1c',
                          style: AppTypography.cardTitle.copyWith(
                            fontSize: 13,
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '6.8 %',
                          style: TextStyle(
                            fontFamily: AppTypography.fontMono,
                            fontSize: 12,
                            color: c.textSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const SwaivaBadge(text: '▲ HIGH', type: BadgeType.high),
                ],
              ),
            ),
          ],
        ),
      ),
      chips: const [
        ('Original page', Icons.description_outlined, PathTone.neutral),
        ('Box highlight', Icons.crop_free_rounded, PathTone.neutral),
        ('You confirm', Icons.task_alt_rounded, PathTone.neutral),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Slide 3: see what changed
  // ---------------------------------------------------------------------------
  Widget _buildTrendsSlide(SwaivaColors c) {
    return _slide(
      c,
      eyebrow: 'TRENDS',
      title: 'See what\nchanged',
      titleHighlight: 'changed',
      visual: PaperCard(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Fasting sugar',
                    style: AppTypography.h2.copyWith(color: c.paperStrong),
                  ),
                ),
                const SizedBox(width: 8),
                const SwaivaBadge(
                  text: '−12 mg/dL',
                  type: BadgeType.ok,
                  onPaper: true,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: c.paperTint,
                borderRadius: BorderRadius.circular(c.radiusTile),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildTrendPoint(c, 'Jan', '110', isAbnormal: true),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: c.paperAccent,
                  ),
                  _buildTrendPoint(c, 'Aug', '104', isAbnormal: true),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: c.paperAccent,
                  ),
                  _buildTrendPoint(c, 'Nov', '98', isAbnormal: false),
                ],
              ),
            ),
          ],
        ),
      ),
      chips: const [
        ('Auto-grouped', Icons.timeline_rounded, PathTone.neutral),
        ('Range bands', Icons.straighten_rounded, PathTone.neutral),
        ('On-phone maths', Icons.calculate_outlined, PathTone.local),
      ],
    );
  }

  Widget _buildTrendPoint(
    SwaivaColors c,
    String date,
    String val, {
    required bool isAbnormal,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          val,
          style: TextStyle(
            fontFamily: AppTypography.fontMono,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: isAbnormal ? c.paperHighFg : c.paperOkFg,
          ),
        ),
        const SizedBox(height: 2),
        Text(date, style: TextStyle(fontSize: 11, color: c.paperBody)),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Slide 4: ask and prepare
  // ---------------------------------------------------------------------------
  Widget _buildQaAndPrepSlide(SwaivaColors c) {
    return _slide(
      c,
      eyebrow: 'ASK',
      title: 'Ask and\nprepare',
      titleHighlight: 'prepare',
      visual: SwTile(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: c.userBubble,
                  borderRadius: BorderRadius.circular(c.radiusTile),
                ),
                child: Text(
                  'How is my sugar trending?',
                  style: TextStyle(fontSize: 12, color: c.onUserBubble),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: c.surfaceSub,
                borderRadius: BorderRadius.circular(c.radiusTile),
              ),
              child: Row(
                children: [
                  const IconChip(Icons.picture_as_pdf_outlined, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Visit brief',
                      style: AppTypography.cardTitle.copyWith(
                        fontSize: 13,
                        color: c.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const SwaivaBadge(text: 'Ready', type: BadgeType.ok),
                ],
              ),
            ),
          ],
        ),
      ),
      chips: const [
        ('Cited answers', Icons.format_quote_rounded, PathTone.neutral),
        ('Visit brief', Icons.picture_as_pdf_outlined, PathTone.neutral),
        ('You approve sends', Icons.shield_outlined, PathTone.local),
      ],
    );
  }

  // Shared slide pieces
  // ---------------------------------------------------------------------------
  /// Centres a slide vertically when it is shorter than the page, and
  /// scrolls when it is taller (small phones, large text).
  Widget _scroll({required List<Widget> children}) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 20).clamp(0, double.infinity),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ),
    );
  }

  /// Title with the highlighted phrase in the hero's accent.
  Widget _title(
    SwaivaColors c,
    String title,
    String highlight, {
    bool hero = false,
  }) {
    return Text.rich(
      TextSpan(
        style: AppTypography.h1.copyWith(
          color: c.title,
          fontSize: hero ? (c.isLight ? 36 : 32) : 28,
          letterSpacing: hero ? (c.isLight ? -1.8 : -1.76) : -1.3,
          height: 1.1,
        ),
        children: [
          TextSpan(text: title.replaceAll(highlight, '')),
          TextSpan(
            text: highlight,
            style: TextStyle(
              color: c.heroEm,
              fontWeight: c.isLight ? FontWeight.w500 : FontWeight.w400,
              background: c.heroEmUnderline == null
                  ? null
                  : (Paint()..color = c.heroEmUnderline!),
            ),
          ),
        ],
      ),
    );
  }

  Widget _slide(
    SwaivaColors c, {
    required String eyebrow,
    required String title,
    required String titleHighlight,
    required Widget visual,
    required List<(String, IconData, PathTone)> chips,
  }) {
    return _scroll(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Eyebrow(eyebrow),
              const SizedBox(height: 10),
              _title(c, title, titleHighlight),
            ],
          ),
        ),
        visual,
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, icon, tone) in chips)
                SwChip(label, icon: icon, tone: tone),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom controls (`.sdock`)
  // ---------------------------------------------------------------------------
  Widget _buildBottomControls(SwaivaColors c) {
    final isLastPage = _currentPage == _totalPages - 1;
    return SwDock(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_totalPages, (i) {
              final isCurrent = i == _currentPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: isCurrent ? 24 : 7,
                height: 7,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: isCurrent ? c.primary : c.line,
                ),
              );
            }),
          ),
        ),
        if (isLastPage) ...[
          SwButton(
            'Start',
            onPressed: _isLoading ? null : () => _completeOnboarding(),
          ),
          SwButton.ghost(
            'Try samples',
            icon: Icons.dataset_outlined,
            onPressed: _isLoading
                ? null
                : () => _completeOnboarding(loadSampleData: true),
          ),
        ] else
          SwButton('Next', onPressed: _nextPage),
      ],
    );
  }
}
