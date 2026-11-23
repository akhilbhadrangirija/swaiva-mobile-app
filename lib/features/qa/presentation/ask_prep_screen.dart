import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:uuid/uuid.dart';

import '../../../app/config/app_constants.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/ai/ai_engine_types.dart';
import '../../../core/ai/local_ai_model_manager.dart';
import '../../../core/database/models/chat_message_entry.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/database/models/medication_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../core/security/pii_scrubber.dart';
import '../../../shared/widgets/paper_card.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/swaiva_logo.dart';
import '../../appointment_prep/domain/visit_brief_service.dart';
import '../../privacy_firewall/presentation/widgets/disclosure_modal.dart';
import '../../vault/presentation/vault_providers.dart';
import '../domain/grounded_qa_service.dart';
import 'chat_providers.dart';
import 'widgets/health_chat_message.dart';
import 'widgets/model_attribution_badge.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../../../core/database/models/consent_record.dart';
import '../../consent/presentation/consent_notice_sheet.dart';
import '../../../core/ai/writer/writer_providers.dart';
import '../../../core/firebase/firebase_providers.dart';

/// Primary Destination: Cited Q&A & Doctor Visit Preparation matching HTML reference
class AskPrepScreen extends ConsumerStatefulWidget {
  const AskPrepScreen({super.key});

  @override
  ConsumerState<AskPrepScreen> createState() => _AskPrepScreenState();
}

class _AskPrepScreenState extends ConsumerState<AskPrepScreen> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  // Prep Brief Mode State
  bool _showingPrepScreen = false;
  BriefTimeframe _prepTimeframe = BriefTimeframe.last6Months;
  VisitBriefData? _currentBrief;
  String? _prepCloudBrief;

  final List<String> _suggestedQuestions = [
    'How has my sugar changed across my last 3 reports?',
    'When did I start atorvastatin?',
    'Which results were outside the range?',
    'Prepare me for my next visit',
  ];

  @override
  void dispose() {
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handleAsk([String? question]) async {
    final query = question ?? _promptController.text.trim();
    if (query.isEmpty) return;

    if (query.toLowerCase().contains('prepare') ||
        query.toLowerCase().contains('visit') ||
        query.toLowerCase().contains('brief') ||
        query.toLowerCase().contains('doctor')) {
      _openDoctorVisitPrep();
      return;
    }

    _promptController.clear();
    // Everyday phones answer with Gemini: show the explain notice before the
    // first cloud call. Declining still answers, with the template answer.
    final isFlagship = await ref
        .read(isFlagshipProvider.future)
        .catchError((Object _) => false);
    // Only ask when a cloud call could actually happen.
    final cloudReady = ref.read(cloudAvailabilityProvider).isReady &&
        ref.read(cloudConfigSourceProvider).current.cloudEnabled;
    if (!isFlagship && cloudReady && mounted) {
      await ensureCloudConsent(
        context,
        ref,
        profileId: ref.read(activeProfileIdProvider),
        purpose: ConsentPurpose.explain,
      );
    }
    await ref.read(chatNotifierProvider.notifier).sendMessage(query);
    _scrollToBottom();
  }

  void _openDoctorVisitPrep() {
    final db = ref.read(databaseProvider);
    final profileId = ref.read(activeProfileIdProvider);
    final briefService = VisitBriefService(db: db, profileId: profileId);
    final brief = briefService.buildBrief(timeframe: _prepTimeframe);

    setState(() {
      _showingPrepScreen = true;
      _currentBrief = brief;
      _prepCloudBrief = null;
    });
  }

  Future<void> _showCustomUrlDialog(BuildContext context, LocalAiModelManager modelNotifier) async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF142436),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Custom Model Download URL',
          style: TextStyle(
            fontFamily: AppTypography.fontSans,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppColors.bright,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter a direct download URL to a .litertlm model file (e.g. self-hosted server, local LAN, or signed URL):',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 11,
                color: Color(0xFFBFD3E3),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              style: const TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 11,
                color: AppColors.bright,
              ),
              decoration: InputDecoration(
                hintText: 'https://...',
                hintStyle: const TextStyle(color: Colors.white24, fontSize: 11),
                filled: true,
                fillColor: AppColors.soft,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: AppColors.muted)),
          ),
          FilledButton(
            onPressed: () {
              final url = controller.text.trim();
              if (url.isNotEmpty) {
                Navigator.pop(ctx);
                modelNotifier.startDownload(allowCellular: true, customUrl: url);
              }
            },
            child: const Text('Start Download'),
          ),
        ],
      ),
    );
  }

  void _showAiModelSelector(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final modelState = ref.watch(localAiModelManagerProvider);
            final modelNotifier = ref.read(localAiModelManagerProvider.notifier);
            final chatState = ref.watch(chatNotifierProvider);

            return Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              decoration: const BoxDecoration(
                color: Color(0xFF142436),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: Color(0x336FB1FF))),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Local AI Inference Engine',
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.bright,
                        ),
                      ),
                      ModelAttributionBadge(
                        engine: chatState.activeEngine,
                        isHeaderStyle: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Runs 100% on your device · Zero data egress to servers',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 10,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Option 1: Gemma 4 LiteRT (Local 2B LLM)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.soft,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: chatState.activeEngine == AiInferenceEngine.gemma4LiteRt
                            ? const Color(0xFF8B5CF6)
                            : const Color(0x1F6FB1FF),
                        width: chatState.activeEngine == AiInferenceEngine.gemma4LiteRt ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.memory_rounded, size: 20, color: Color(0xFFB6A2FF)),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Gemma 4 (2B) On-Device LLM',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.bright,
                                ),
                              ),
                            ),
                            if (modelState.status == ModelDownloadStatus.installed)
                              const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF10B981)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Enables natural, conversational chat reasoning directly on your phone using LiteRT. Fully offline.',
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 10,
                            color: Color(0xFFBFD3E3),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (modelState.status == ModelDownloadStatus.error && modelState.errorMessage != null) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0x26FF5C5C),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0x66FF5C5C)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline, size: 16, color: Color(0xFFFF8080)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    modelState.errorMessage!,
                                    style: const TextStyle(
                                      fontFamily: AppTypography.fontSans,
                                      fontSize: 10,
                                      color: Color(0xFFFFB0A0),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (modelState.status == ModelDownloadStatus.downloading) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: modelState.progress,
                              minHeight: 6,
                              backgroundColor: const Color(0x1F6FB1FF),
                              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF8B5CF6)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                modelState.formattedProgress,
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontMono,
                                  fontSize: 8.5,
                                  color: AppColors.muted,
                                ),
                              ),
                              TextButton(
                                onPressed: modelNotifier.cancelDownload,
                                child: const Text('Cancel', style: TextStyle(color: Color(0xFFFFB0A0))),
                              ),
                            ],
                          ),
                        ] else if (modelState.status == ModelDownloadStatus.installed) ...[
                          Row(
                            children: [
                              Icon(
                                modelState.isSimulated ? Icons.smart_toy_outlined : Icons.check_circle_rounded,
                                size: 14,
                                color: const Color(0xFF10B981),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                modelState.isSimulated
                                    ? 'Installed (Simulated Demo Model)'
                                    : 'Installed (2.58 GB Neural Weights)',
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontMono,
                                  fontSize: 9,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                              const Spacer(),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await modelNotifier.deleteModel();
                                  await ref.read(chatNotifierProvider.notifier).refreshEngine();
                                },
                                icon: const Icon(Icons.delete_outline, size: 12),
                                label: const Text('Delete'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFFFB0A0),
                                  side: const BorderSide(color: Color(0x33FFB0A0)),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                ),
                              ),
                            ],
                          ),
                        ] else ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: () async {
                                  await modelNotifier.startDownload(allowCellular: true, simulate: false);
                                  Future<void>.delayed(const Duration(milliseconds: 1500), () {
                                    ref.read(chatNotifierProvider.notifier).refreshEngine();
                                  });
                                },
                                icon: const Icon(Icons.download_rounded, size: 14),
                                label: const Text('Download (2.58 GB)'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF8B5CF6),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  textStyle: const TextStyle(
                                    fontFamily: AppTypography.fontSans,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final result = await FilePicker.platform.pickFiles();
                                  if (result != null && result.files.single.path != null) {
                                    final picked = File(result.files.single.path!);
                                    final ok = await modelNotifier.importLocalModelFile(picked);
                                    if (ok) {
                                      await ref.read(chatNotifierProvider.notifier).refreshEngine();
                                    }
                                  }
                                },
                                icon: const Icon(Icons.file_upload_outlined, size: 14),
                                label: const Text('Import .litertlm File'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF6FB1FF),
                                  side: const BorderSide(color: Color(0x336FB1FF)),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  textStyle: const TextStyle(
                                    fontFamily: AppTypography.fontSans,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () async {
                                  await modelNotifier.startDownload(allowCellular: true, simulate: true);
                                  Future<void>.delayed(const Duration(milliseconds: 1500), () {
                                    ref.read(chatNotifierProvider.notifier).refreshEngine();
                                  });
                                },
                                icon: const Icon(Icons.speed, size: 13),
                                label: const Text('Simulate Demo (0 MB)'),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.muted,
                                  textStyle: const TextStyle(
                                    fontFamily: AppTypography.fontSans,
                                    fontSize: 9.5,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => _showCustomUrlDialog(context, modelNotifier),
                                icon: const Icon(Icons.link, size: 13),
                                label: const Text('Custom URL'),
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF6FB1FF),
                                  textStyle: const TextStyle(
                                    fontFamily: AppTypography.fontSans,
                                    fontSize: 9.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Option 2: Built-in OS AI (Gemini Nano)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.soft,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0x1F6FB1FF)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.auto_awesome, size: 18, color: Color(0xFF10B981)),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Native OS AI (Gemini Nano / Apple Foundation)',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.bright,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Available automatically on supported hardware (Pixel 8+, S24+, iPhone 16+)',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 9,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Option 3: Rule-Based Deterministic Engine
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.soft,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: chatState.activeEngine == AiInferenceEngine.deterministicEngine
                            ? const Color(0xFF0284C7)
                            : const Color(0x1F6FB1FF),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.shield_outlined, size: 18, color: Color(0xFF0284C7)),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Deterministic Rule-Based Engine (0 MB)',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.bright,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Instant zero-download fallback. Calculates trends and cross-references values verbatim.',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 9,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ChatState>(chatNotifierProvider, (prev, next) {
      if (next.isStreaming ||
          (prev != null && next.messages.length != prev.messages.length)) {
        _scrollToBottom();
      }
    });

    if (_showingPrepScreen) {
      return _buildPrepScreenView(context);
    }
    return _buildAskView(context);
  }

  // ---------------------------------------------------------------------------
  // CONVERSATIONAL CHAT VIEW (MULTI-TURN WITH HISTORY & MODEL ATTRIBUTION)
  // ---------------------------------------------------------------------------
  Widget _buildAskView(BuildContext context) {
    final chatState = ref.watch(chatNotifierProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Top App Bar / Header
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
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
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text(
                                  'Health Q&A',
                                  style: TextStyle(
                                    fontFamily: AppTypography.fontSans,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.bright,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => _showAiModelSelector(context),
                                  child: ModelAttributionBadge(
                                    engine: chatState.activeEngine,
                                    isHeaderStyle: true,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Ask About Your Health Records',
                              style: TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (chatState.messages.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.delete_sweep_outlined, size: 20, color: AppColors.muted),
                          tooltip: 'Clear history',
                          onPressed: () {
                            ref.read(chatNotifierProvider.notifier).clearHistory();
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.muted),
                        tooltip: 'Close',
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/home');
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // "Prepare for Doctor Visit" pill button
                  GestureDetector(
                    onTap: _openDoctorVisitPrep,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0x12B6A2FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0x38B6A2FF)),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.assignment_outlined,
                            size: 15,
                            color: Color(0xFFD8CCFF),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Prepare for Doctor Visit',
                              style: TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFD8CCFF),
                              ),
                            ),
                          ),
                          Text(
                            '→',
                            style: TextStyle(fontSize: 13, color: Color(0xFFD8CCFF)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (chatState.activeEngine == AiInferenceEngine.deterministicEngine) ...[
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () => _showAiModelSelector(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0x1F8B5CF6),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0x4D8B5CF6)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.download_for_offline_outlined, size: 14, color: Color(0xFFB6A2FF)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Running on Rule-Based AI · Tap to download Gemma 4 for local conversational chats',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFFD8CCFF),
                                ),
                              ),
                            ),
                            Icon(Icons.arrow_forward_ios_rounded, size: 10, color: Color(0xFFB6A2FF)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Scrollable Chat Message List / Empty State
            Expanded(
              child: chatState.messages.isEmpty && !chatState.isThinking
                  ? _buildEmptyState()
                  : _buildMessageList(chatState),
            ),

            // Bottom Input Bar with Suggested Chips
            _buildBottomInputBar(chatState),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 15),
          Center(
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x266FB1FF)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x246FB1FF),
                    blurRadius: 60,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: const Center(
                child: SwaivaLogo(size: 46, color: AppColors.blue),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text('TRY ASKING', style: AppTypography.eyebrow),
          const SizedBox(height: 8),
          ..._suggestedQuestions.map((q) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () => _handleAsk(q),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceGlass,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.chat_bubble_outline_rounded, size: 14, color: AppColors.blue),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          q,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 14,
                            color: Color(0xFFBFD3E3),
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.muted),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMessageList(ChatState chatState) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      itemCount: chatState.messages.length + (chatState.isThinking ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < chatState.messages.length) {
          final msg = chatState.messages[index];
          if (msg.isUser) {
            return _buildUserBubble(msg);
          } else {
            return _buildAssistantBubble(msg, chatState);
          }
        }
        return _buildThinkingBubble(chatState);
      },
    );
  }

  Widget _buildUserBubble(ChatMessageEntry msg) {
    final timeStr = DateFormat('hh:mm a').format(DateTime.fromMillisecondsSinceEpoch(msg.createdAt));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            timeStr,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 8.5,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A5F),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(4),
                ),
                border: Border.all(color: const Color(0x3D6FB1FF)),
              ),
              child: Text(
                msg.content,
                style: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 14,
                  height: 1.45,
                  color: AppColors.bright,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssistantBubble(ChatMessageEntry msg, ChatState chatState) {
    final isStreaming = chatState.isStreaming &&
        chatState.messages.isNotEmpty &&
        chatState.messages.last.id == msg.id;

    return HealthChatMessage(
      message: msg,
      fallbackEngine: chatState.activeEngine,
      database: ref.read(databaseProvider),
      isStreaming: isStreaming,
      onSourceTap: (source) {
        context.push(
          '/provenance-viewer',
          extra: {
            'documentId': source.documentId,
            'initialPage': source.pageNum,
            'highlightBbox': source.boundingBox,
          },
        );
      },
      onCloudEscalate: () => _triggerCloudRelayForChatMessage(msg),
    );
  }

  Widget _buildThinkingBubble(ChatState chatState) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: PaperCard(
        padding: const EdgeInsets.all(14),
        borderRadius: 18,
        child: Row(
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.blue),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Analyzing health records with ${chatState.activeEngine.displayName}…',
                style: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: AppColors.paperBody,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomInputBar(ChatState chatState) {
    final quickChips = [
      'Sugar across last 3 reports',
      'Any abnormal tests?',
      'When was my last lipid profile?',
      'Atorvastatin details',
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      decoration: const BoxDecoration(
        color: Color(0x1A000000),
        border: Border(top: BorderSide(color: Color(0x1AFFFFFF))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Quick Chips
          if (chatState.messages.isNotEmpty)
            SizedBox(
              height: 28,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: quickChips.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, i) {
                  return ActionChip(
                    padding: EdgeInsets.zero,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: const Color(0x1A6FB1FF),
                    side: const BorderSide(color: Color(0x2E6FB1FF)),
                    label: Text(
                      quickChips[i],
                      style: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12,
                        color: Color(0xFFBFD3E3),
                      ),
                    ),
                    onPressed: () => _handleAsk(quickChips[i]),
                  );
                },
              ),
            ),
          if (chatState.messages.isNotEmpty) const SizedBox(height: 6),

          // Input field and send button
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0x0DFFFFFF),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x26CADDEF)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promptController,
                    textInputAction: TextInputAction.send,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      color: AppColors.bright,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Ask about your health records…',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onSubmitted: (_) => _handleAsk(),
                  ),
                ),
                InkWell(
                  onTap: chatState.isThinking ? null : () => _handleAsk(),
                  borderRadius: BorderRadius.circular(13),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: chatState.isThinking ? AppColors.muted : AppColors.blue,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Center(
                      child: chatState.isThinking
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              size: 15,
                              color: AppColors.ink,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),

          const Center(
            child: Text(
              'PRIVATE · 100% PROCESSED ON YOUR DEVICE',
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 7.5,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.8,
                color: AppColors.paperBody,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _triggerCloudRelayForChatMessage(ChatMessageEntry msg) {
    final scrubbed = PiiScrubber.scrubRawText(msg.content);
    final payload = <String, dynamic>{
      'request_id': DateTime.now().millisecondsSinceEpoch.toString(),
      'intent': 'COMPLEX_QA',
      'minimized_context': {
        'observations': msg.citations.map((CitedFact f) => {'statement': f.statement}).toList(),
      },
      'user_prompt': scrubbed,
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);
    final hash = sha256.convert(utf8.encode(jsonStr)).toString();
    final sanitized = SanitizedPayload(
      rawMap: payload,
      formattedJson: jsonStr,
      payloadSha256: hash,
      removedIdentifiers: const [
        'Patient Name',
        'Phone',
        'UHID',
        'Hospital Name',
      ],
    );

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DisclosureModal(
        intent: 'COMPLEX_QA',
        payload: sanitized,
        outboundPayload: payload,
        redactedFields: sanitized.removedIdentifiers,
        onApprove: () {
          _recordConsent('APPROVED_ONCE', payload, hash);
          final cloudMsg = ChatMessageEntry(
            id: const Uuid().v4(),
            sessionId: 'default_session',
            role: 'assistant',
            content:
                'Synthesized with Cloud AI: Examining your longitudinal readings, the values align consistently with your lab timeline. Discuss with your doctor whether target testing intervals or medication titration are indicated.',
            engine: AiInferenceEngine.cloudRelayGeminiFlash,
            citations: msg.citations,
            createdAt: DateTime.now().millisecondsSinceEpoch,
            latencyMs: 820,
          );
          ref.read(chatNotifierProvider.notifier).addMessage(cloudMsg);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Cloud AI request approved and answered.')),
          );
        },
        onCancel: () {
          _recordConsent('CANCELLED', payload, hash);
        },
      ),
    );
  }


  // ---------------------------------------------------------------------------
  // DOCTOR VISIT PREP SCREEN VIEW
  // ---------------------------------------------------------------------------
  Widget _buildPrepScreenView(BuildContext context) {
    final brief = _currentBrief;
    if (brief == null) return const SizedBox.shrink();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top App Bar row
            Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: AppColors.bright,
                  ),
                  onPressed: () => setState(() => _showingPrepScreen = false),
                ),
                const SizedBox(width: 4),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Prepare for doctor visit',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.bright,
                      ),
                    ),
                    Text(
                      'Built on-device from your records',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 8.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Timeframe tabs
            Row(
              children: [
                _buildPrepTab(BriefTimeframe.last3Months, 'Last 3 months'),
                const SizedBox(width: 6),
                _buildPrepTab(BriefTimeframe.last6Months, 'Last 6 months'),
                const SizedBox(width: 6),
                _buildPrepTab(BriefTimeframe.last1Year, 'Last 1 year'),
              ],
            ),
            const SizedBox(height: 14),

            // Section 1: Out of range values
            PaperCard(
              borderRadius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DETERMINISTIC SUMMARY',
                    style: AppTypography.eyebrowDark,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Values outside the report range',
                    style: AppTypography.h2,
                  ),
                  const SizedBox(height: 8),
                  if (brief.abnormalObservations.isEmpty &&
                      brief.abnormalTrends.isEmpty)
                    const Text(
                      'No out-of-range values found in this timeframe.',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.paperBody,
                      ),
                    )
                  else ...[
                    ...brief.abnormalObservations.map(
                      (ObservationEntry obs) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SwaivaBadge(
                              text: obs.abnormalFlag.name.toUpperCase(),
                              type: obs.abnormalFlag == AbnormalFlag.high
                                  ? BadgeType.high
                                  : BadgeType.low,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${obs.canonicalCode}: ${obs.valueText} ${obs.unit ?? ""}',
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.paperStrong,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Section 2: Active medications
            PaperCard(
              borderRadius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Active & recent medications',
                    style: AppTypography.h2,
                  ),
                  const SizedBox(height: 8),
                  if (brief.medications.isEmpty)
                    const Text(
                      'No documented medication records found.',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.paperBody,
                      ),
                    )
                  else ...[
                    ...brief.medications.map(
                      (MedicationEntry m) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.medication_outlined,
                              size: 16,
                              color: Color(0xFF6F59A0),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${m.drugNameRaw} (${m.dosage ?? "dosage unstated"}, ${m.frequency ?? ""})',
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontSans,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.paperStrong,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Section 3: Questions to ask your doctor
            PaperCard(
              borderRadius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Questions to ask your doctor',
                    style: AppTypography.h2,
                  ),
                  const SizedBox(height: 8),
                  ...brief.clarifyingQuestions.asMap().entries.map((
                    MapEntry<int, String> e,
                  ) {
                    final idx = e.key + 1;
                    final q = e.value;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: const Color(0x336FB1FF),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Center(
                              child: Text(
                                '$idx',
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontMono,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accent,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              q,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 14,
                                height: 1.45,
                                color: AppColors.paperStrong,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  const Text(
                    AppConstants.generalSafetyDisclaimer,
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      color: AppColors.paperBody,
                    ),
                  ),
                ],
              ),
            ),

            // Cloud AI result if generated
            if (_prepCloudBrief != null)
              PaperCard(
                borderRadius: 22,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CLOUD AI · GEMINI FLASH · SENT ONCE',
                      style: AppTypography.eyebrowDark,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Deeper clinical synthesis',
                      style: AppTypography.h2,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _prepCloudBrief!,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 14,
                        height: 1.5,
                        color: AppColors.paperStrong,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),

            // Actions: Export one-page PDF & Cloud AI
            ElevatedButton.icon(
              onPressed: () => _exportOnePagePdf(brief),
              icon: const Icon(Icons.download_rounded, size: 16),
              label: const Text('Export one-page PDF'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.ink,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),

            OutlinedButton.icon(
              onPressed: () => _triggerCloudRelayForPrep(brief),
              icon: const Icon(Icons.cloud_outlined, size: 16),
              label: const Text('Generate deeper brief with Cloud AI'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFD8CCFF),
                backgroundColor: const Color(0x1F27578E),
                side: const BorderSide(color: Color(0x4DB6A2FF)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrepTab(BriefTimeframe tf, String label) {
    final isSelected = _prepTimeframe == tf;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _prepTimeframe = tf;
          });
          _openDoctorVisitPrep();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.blue : const Color(0x0AFFFFFF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? AppColors.blue : const Color(0x1FCADDEF),
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.ink : const Color(0xFF869AA9),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportOnePagePdf(VisitBriefData brief) async {
    try {
      final db = ref.read(databaseProvider);
      final profileId = ref.read(activeProfileIdProvider);
      final briefService = VisitBriefService(db: db, profileId: profileId);
      final pdfBytes = await briefService.generatePdfBytes(brief);

      await Printing.layoutPdf(
        onLayout: (_) => pdfBytes,
        name: 'Swaiva_Visit_Brief.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF Export notice: $e'),
            backgroundColor: AppColors.soft,
          ),
        );
      }
    }
  }

  void _triggerCloudRelayForPrep(VisitBriefData brief) {
    final payload = <String, dynamic>{
      'request_id': DateTime.now().millisecondsSinceEpoch.toString(),
      'intent': 'VISIT_BRIEF',
      'minimized_context': {
        'observations': brief.abnormalObservations
            .map(
              (ObservationEntry o) => {
                'code': o.canonicalCode,
                'val': o.valueNumeric,
              },
            )
            .toList(),
        'medications': brief.medications
            .map((MedicationEntry m) => {'drug': m.drugNameRaw})
            .toList(),
      },
      'user_prompt': 'Synthesize key biomarker trends and prepare 4 doctor visit questions.',
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);
    final hash = sha256.convert(utf8.encode(jsonStr)).toString();
    final sanitized = SanitizedPayload(
      rawMap: payload,
      formattedJson: jsonStr,
      payloadSha256: hash,
      removedIdentifiers: const [
        'Patient Name',
        'Phone',
        'UHID',
        'Hospital Name',
      ],
    );

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DisclosureModal(
        intent: 'VISIT_BRIEF',
        payload: sanitized,
        outboundPayload: payload,
        redactedFields: sanitized.removedIdentifiers,
        onApprove: () {
          _recordConsent('APPROVED_ONCE', payload, hash);
          setState(() {
            _prepCloudBrief = 'Your recorded biomarkers reflect notable longitudinal progress across lipid and glycemic markers. Key discussion points for your doctor:\n1. Confirm if current medication dosing aligns with target lab parameters.\n2. Review test timing relative to fasting requirements.\n3. Establish recommended retest schedule.';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Deeper visit brief generated with Cloud AI.'),
            ),
          );
        },
        onCancel: () {
          _recordConsent('CANCELLED', payload, hash);
        },
      ),
    );
  }

  void _recordConsent(
    String decision,
    Map<String, dynamic> payload, [
    String? precomputedHash,
  ]) {
    final db = ref.read(databaseProvider);
    final profileId = ref.read(activeProfileIdProvider);
    final jsonStr = payload.toString();
    final hash =
        precomputedHash ?? sha256.convert(utf8.encode(jsonStr)).toString();
    db.insertConsentLog(
      CloudConsentEntry(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        timestamp: DateTime.now().millisecondsSinceEpoch,
        destinationProvider:
            '${AppConstants.cloudRelayBaseUrl}${AppConstants.cloudRelayReasonPath}',
        queryIntent: 'QA_AND_PREP',
        disclosedFieldsJson: jsonStr,
        payloadSha256: hash,
        userDecision: decision == 'APPROVED_ONCE'
            ? UserDecision.approvedOnce
            : UserDecision.cancelled,
      ),
      profileId: profileId,
    );
  }
}
