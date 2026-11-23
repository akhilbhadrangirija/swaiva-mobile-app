import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../shared/widgets/paper_card.dart';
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
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          if (_currentPage < _totalPages - 1)
            TextButton(
              onPressed: () => _completeOnboarding(),
              child: const Text(
                'Skip',
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (page) => setState(() => _currentPage = page),
                children: [
                  _buildVaultSlide(),
                  _buildProvenanceSlide(),
                  _buildTrendsSlide(),
                  _buildQaAndPrepSlide(),
                ],
              ),
            ),
            _buildBottomControls(),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Slide 1: On-Device Encrypted Vault
  // ---------------------------------------------------------------------------
  Widget _buildVaultSlide() {
    return _buildSlideLayout(
      eyebrow: '100% ON-DEVICE PRIVACY',
      title: 'Your health\nhas a memory.',
      titleHighlight: 'has a memory.',
      subtitle:
          'Swaiva stores your lab reports, prescriptions, and health records exclusively in an encrypted vault on this device. Zero cloud storage, zero tracking.',
      visual: Container(
        height: 220,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: const Color(0x266FB1FF)),
          gradient: const RadialGradient(
            colors: [Color(0x266FB1FF), Colors.transparent],
            radius: 0.65,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 96,
                height: 96,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0x1A6FB1FF),
                  border: Border.all(color: const Color(0x4D6FB1FF), width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x336FB1FF),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Center(
                  child: SwaivaLogo(size: 48, color: AppColors.blue),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x1F3D9A7A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x4D3D9A7A)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_rounded, size: 12, color: AppColors.ok),
                    SizedBox(width: 5),
                    Text(
                      'AES-256-GCM VAULT · ZERO EGRESS',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: AppColors.ok,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      features: const [
        'Hardware Keystore-derived master key',
        'Biometric authentication on launch',
        'Works completely in Airplane Mode',
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Slide 2: Provenance & Document Verification
  // ---------------------------------------------------------------------------
  Widget _buildProvenanceSlide() {
    return _buildSlideLayout(
      eyebrow: 'PROVENANCE & INTEGRITY',
      title: 'Every number linked\nto its source.',
      titleHighlight: 'to its source.',
      subtitle:
          'Never wonder if an AI is hallucinating your medical numbers. Tap any extracted value to jump directly to the exact page and highlighted box on the original report.',
      visual: Container(
        height: 220,
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF0F1722),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: const Color(0x266FB1FF)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.description_outlined, size: 14, color: AppColors.blue),
                    SizedBox(width: 6),
                    Text(
                      'ORIGINAL LAB REPORT (PAGE 1)',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 9,
                        letterSpacing: 0.8,
                        color: AppColors.bright,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0x263D9A7A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '100% CITED',
                    style: TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ok,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.electric, width: 1.5),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0x266FB1FF),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.crop_free_rounded, size: 18, color: AppColors.electric),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'HbA1c Glycated Hemoglobin',
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.bright,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Result: 6.8% · [Printed Range: 4.0 - 5.6%]',
                          style: TextStyle(
                            fontFamily: AppTypography.fontMono,
                            fontSize: 10,
                            color: Color(0xFFFFB0A0),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SwaivaBadge(
                    text: '▲ HIGH',
                    type: BadgeType.high,
                  ),
                ],
              ),
            ),
            const Spacer(),
            const Center(
              child: Text(
                '✦ Tap any cited observation to inspect original scan coordinates',
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFF8CA0B1),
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
  Widget _buildTrendsSlide() {
    return _buildSlideLayout(
      eyebrow: 'LONGITUDINAL COMPARISON',
      title: 'See what changed\nover time.',
      titleHighlight: 'over time.',
      subtitle:
          'Tests that appear across two or more reports are automatically tracked. Swaiva calculates point deltas and percent changes with 100% on-device arithmetic.',
      visual: PaperCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LONGITUDINAL METRIC', style: AppTypography.eyebrowDark),
                    SizedBox(height: 3),
                    Text('Fasting Blood Sugar', style: AppTypography.h2),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0x1F3D9A7A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '−6 mg/dL (−5.5%)',
                    style: TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ok,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              height: 70,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0x08155E9F),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x17155E9F)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildTrendPoint('Jan 2025', '110 mg/dL', isAbnormal: true),
                  const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.accent),
                  _buildTrendPoint('Aug 2025', '104 mg/dL', isAbnormal: true),
                  const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.accent),
                  _buildTrendPoint('Nov 2025', '98 mg/dL', isAbnormal: false),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Normal Reference: 70–99 mg/dL',
                  style: TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 9.5,
                    color: AppColors.paperBody,
                  ),
                ),
                Text(
                  'On-device math · Zero AI hallucinations',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 9.5,
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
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

  Widget _buildTrendPoint(String date, String val, {required bool isAbnormal}) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          val,
          style: TextStyle(
            fontFamily: AppTypography.fontMono,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: isAbnormal ? AppColors.high : AppColors.ok,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          date,
          style: const TextStyle(
            fontFamily: AppTypography.fontSans,
            fontSize: 8.5,
            color: AppColors.paperBody,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Slide 4: Q&A & Doctor Visit Preparation
  // ---------------------------------------------------------------------------
  Widget _buildQaAndPrepSlide() {
    return _buildSlideLayout(
      eyebrow: 'CITED Q&A & DOCTOR VISIT PREP',
      title: 'Ready for your\nnext appointment.',
      titleHighlight: 'next appointment.',
      subtitle:
          'Ask questions in conversational language with real-time streaming answers. Generate a structured, printable 1-page A4 brief for your doctor in seconds.',
      visual: Container(
        height: 220,
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF0F1722),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: const Color(0x266FB1FF)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: const Color(0x268B5CF6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.smart_toy_outlined, size: 16, color: AppColors.violet),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Streaming On-Device Health Intelligence',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.bright,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0x1F1E3A5F),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                '“How has my fasting sugar changed across my last 3 reports?”',
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 11.5,
                  color: Color(0xFFBFD3E3),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0x1F6FB1FF)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.picture_as_pdf_outlined, size: 16, color: Color(0xFFFFB0A0)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '1-Page Printable Doctor Visit Brief (A4 PDF)',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.bright,
                      ),
                    ),
                  ),
                  Text(
                    'Ready',
                    style: TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 9,
                      color: AppColors.ok,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            const Row(
              children: [
                Icon(Icons.shield_outlined, size: 12, color: AppColors.blue),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Visible Privacy Firewall: inspect every field before optional cloud reasoning',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 9.5,
                      color: Color(0xFF8CA0B1),
                    ),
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
  // Shared Slide Builder
  // ---------------------------------------------------------------------------
  Widget _buildSlideLayout({
    required String eyebrow,
    required String title,
    required String titleHighlight,
    required String subtitle,
    required Widget visual,
    required List<String> features,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eyebrow, style: AppTypography.eyebrow),
          const SizedBox(height: 6),
          RichText(
            text: TextSpan(
              style: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 28,
                fontWeight: FontWeight.w600,
                height: 1.12,
                letterSpacing: -1.2,
                color: Color(0xFFEEF7FF),
              ),
              children: [
                TextSpan(text: title.replaceAll(titleHighlight, '')),
                TextSpan(
                  text: titleHighlight,
                  style: const TextStyle(
                    color: Color(0xFF89C6FF),
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: const TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 13,
              height: 1.45,
              color: Color(0xFF8CA0B1),
            ),
          ),
          const SizedBox(height: 14),
          visual,
          const SizedBox(height: 14),
          ...features.map((feat) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.blue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        feat,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12,
                          color: Color(0xFFCADDEF),
                        ),
                      ),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom Controls
  // ---------------------------------------------------------------------------
  Widget _buildBottomControls() {
    final isLastPage = _currentPage == _totalPages - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: AppColors.ink,
        border: Border(top: BorderSide(color: Color(0x14CADDEF))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Dots indicator
          Row(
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
                  color: isCurrent ? AppColors.blue : const Color(0x26CADDEF),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),

          if (isLastPage) ...[
            FilledButton(
              onPressed: _isLoading ? null : () => _completeOnboarding(),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.ink,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink),
                    )
                  : const Text('Get Started'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _isLoading ? null : () => _completeOnboarding(loadSampleData: true),
              icon: const Icon(Icons.dataset_outlined, size: 16),
              label: const Text('Explore with Sample Reports'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.bright,
                side: const BorderSide(color: Color(0x336FB1FF)),
                minimumSize: const Size(double.infinity, 44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: _nextPage,
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              label: const Text('Next'),
              iconAlignment: IconAlignment.end,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.ink,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
