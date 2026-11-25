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
/// 1. 100% On-Device Encrypted Vault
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
  // Slide 1: On-Device Encrypted Vault (the `.hero` card)
  // ---------------------------------------------------------------------------
  Widget _buildVaultSlide(SwaivaColors c) {
    return _scroll(
      children: [
        Container(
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
                      '100% ON-DEVICE PRIVACY',
                      color: c.isLight ? c.textSoft : null,
                    ),
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: _title(
                        c,
                        'Your health\nhas a memory.',
                        'has a memory.',
                        hero: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Swaiva stores your lab reports, prescriptions, and '
                      'health records exclusively in an encrypted vault on '
                      'this device. Zero cloud storage, zero tracking.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.55,
                        color: c.textSoft,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const SwChip(
                      'AES-256-GCM VAULT · ZERO EGRESS',
                      icon: Icons.shield_outlined,
                      tone: PathTone.local,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ..._features(c, const [
          'Hardware Keystore-derived master key',
          'Biometric authentication on launch',
          'Works completely in Airplane Mode',
        ]),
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
  // Slide 2: Provenance & Document Verification
  // ---------------------------------------------------------------------------
  Widget _buildProvenanceSlide(SwaivaColors c) {
    return _slide(
      c,
      eyebrow: 'PROVENANCE & INTEGRITY',
      title: 'Every number linked\nto its source.',
      titleHighlight: 'to its source.',
      subtitle:
          'Never wonder if an AI is hallucinating your medical numbers. Tap any extracted value to jump directly to the exact page and highlighted box on the original report.',
      visual: SwTile(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.description_outlined, size: 14, color: c.textSoft),
                const SizedBox(width: 6),
                const Expanded(child: Eyebrow('ORIGINAL LAB REPORT (PAGE 1)')),
                const SizedBox(width: 8),
                const SwaivaBadge(text: '100% CITED', type: BadgeType.ok),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceSub,
                borderRadius: BorderRadius.circular(c.isLight ? 18 : 12),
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
                          'HbA1c Glycated Hemoglobin',
                          style: AppTypography.cardTitle.copyWith(
                            fontSize: 12.5,
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Result: 6.8% · [Printed Range: 4.0 - 5.6%]',
                          style: TextStyle(
                            fontFamily: AppTypography.fontMono,
                            fontSize: 11,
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
            const SizedBox(height: 14),
            Center(
              child: Text(
                '✦ Tap any cited observation to inspect original scan coordinates',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: c.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
      features: const [
        'Side-by-side original scanned PDF and image view',
        'Exact pixel bounding box highlight on every fact',
        'Human-in-the-loop review for low confidence values',
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Slide 3: Longitudinal Trends
  // ---------------------------------------------------------------------------
  Widget _buildTrendsSlide(SwaivaColors c) {
    return _slide(
      c,
      eyebrow: 'LONGITUDINAL COMPARISON',
      title: 'See what changed\nover time.',
      titleHighlight: 'over time.',
      subtitle:
          'Tests that appear across two or more reports are automatically tracked. Swaiva calculates point deltas and percent changes with 100% on-device arithmetic.',
      visual: PaperCard(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.all(16),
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
                      const Eyebrow('LONGITUDINAL METRIC', onPaper: true),
                      const SizedBox(height: 5),
                      Text(
                        'Fasting Blood Sugar',
                        style: AppTypography.h2.copyWith(color: c.paperStrong),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const SwaivaBadge(
                  text: '−6 mg/dL (−5.5%)',
                  type: BadgeType.ok,
                  onPaper: true,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.paperTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildTrendPoint(c, 'Jan 2025', '110 mg/dL', isAbnormal: true),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: c.paperAccent,
                  ),
                  _buildTrendPoint(c, 'Aug 2025', '104 mg/dL', isAbnormal: true),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: c.paperAccent,
                  ),
                  _buildTrendPoint(c, 'Nov 2025', '98 mg/dL', isAbnormal: false),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  'Normal Reference: 70–99 mg/dL',
                  style: TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 11,
                    color: c.paperBody,
                  ),
                ),
                Text(
                  'On-device math · Zero AI hallucinations',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: c.paperAccent,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      features: const [
        'Auto-grouped biomarker history across years',
        'Normal reference range bands and status flags',
        'Pure Dart mathematics — zero generative arithmetic',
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
  // Slide 4: Q&A & Doctor Visit Preparation
  // ---------------------------------------------------------------------------
  Widget _buildQaAndPrepSlide(SwaivaColors c) {
    return _slide(
      c,
      eyebrow: 'CITED Q&A & DOCTOR VISIT PREP',
      title: 'Ready for your\nnext appointment.',
      titleHighlight: 'next appointment.',
      subtitle:
          'Ask questions in conversational language with real-time streaming answers. Generate a structured, printable 1-page A4 brief for your doctor in seconds.',
      visual: SwTile(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconChip(
                  Icons.smart_toy_outlined,
                  tone: IconChipTone.violet,
                  size: 30,
                  iconSize: 16,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Streaming On-Device Health Intelligence',
                    style: AppTypography.cardTitle.copyWith(
                      fontSize: 12,
                      color: c.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: c.userBubble,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '“How has my fasting sugar changed across my last 3 reports?”',
                  style: TextStyle(fontSize: 11.5, color: c.onUserBubble),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.surfaceSub,
                borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.picture_as_pdf_outlined,
                    size: 16,
                    color: c.textSoft,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '1-Page Printable Doctor Visit Brief (A4 PDF)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const SwaivaBadge(text: 'Ready', type: BadgeType.ok),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, size: 12, color: c.link),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Visible Privacy Firewall: inspect every field before optional cloud reasoning',
                    style: TextStyle(fontSize: 11, color: c.textMuted),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      features: const [
        'Real-time token streaming with local on-device AI',
        'Printable 1-page A4 Visit Brief with suggested questions',
        'Zero-trust disclosure firewall before any cloud escalation',
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Shared slide pieces
  // ---------------------------------------------------------------------------
  Widget _scroll({required List<Widget> children}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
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
    required String subtitle,
    required Widget visual,
    required List<String> features,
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
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.55,
                    color: c.textSoft,
                  ),
                ),
              ),
            ],
          ),
        ),
        visual,
        const SizedBox(height: 16),
        ..._features(c, features),
      ],
    );
  }

  List<Widget> _features(SwaivaColors c, List<String> features) => [
    for (final feat in features)
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.check_circle_rounded,
                size: 15,
                color: c.primary,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                feat,
                style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textSoft),
              ),
            ),
          ],
        ),
      ),
  ];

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
            'Get Started',
            onPressed: _isLoading ? null : () => _completeOnboarding(),
          ),
          SwButton.ghost(
            'Explore with Sample Reports',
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
