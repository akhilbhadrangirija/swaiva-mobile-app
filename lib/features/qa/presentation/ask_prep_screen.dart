import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/config/app_constants.dart';
import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/ai/ai_engine_types.dart';
import '../../../core/ai/local_ai_model_manager.dart';
import '../../../core/database/models/chat_message_entry.dart';
import '../../../core/database/models/medication_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/swaiva_icon_button.dart';
import '../../appointment_prep/domain/visit_brief_service.dart';
import '../../vault/presentation/vault_providers.dart';
import 'chat_providers.dart';
import 'widgets/health_chat_message.dart';
import 'widgets/model_attribution_badge.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../../../core/database/models/consent_record.dart';
import '../../consent/presentation/consent_notice_sheet.dart';
import '../../../core/ai/writer/writer_providers.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../visit_brief/domain/doctor_questions.dart';
import '../domain/visit_prep_intent.dart';
import 'visit_brief_request.dart';
import '../../../core/ai/writer/writer_preference.dart';
import '../../privacy_center/presentation/answer_writer_section.dart';

/// Ask: cited answers from the records, plus the visit brief (`renderAsk`
/// and `openBrief` in the design).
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
  bool _suggestingQuestions = false;

  final List<String> _suggestedQuestions = [
    'How has my sugar changed across my last 3 reports?',
    'When did I start atorvastatin?',
    'Which results were outside the range?',
    'Prepare me for my next visit',
  ];

  /// Last Home "Visit brief" request this screen has opened.
  int _briefRequestHandled = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeOpenRequestedBrief(ref.read(visitBriefRequestProvider));
    });
  }

  void _maybeOpenRequestedBrief(int request) {
    if (request == 0 || request == _briefRequestHandled) return;
    _briefRequestHandled = request;
    _openDoctorVisitPrep();
  }

  @override
  void dispose() {
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handleAsk([String? question]) async {
    final query = question ?? _promptController.text.trim();
    if (query.isEmpty) return;

    if (VisitPrepIntent.matches(query)) {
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
    if (!mounted) return;
    await ref.read(chatNotifierProvider.notifier).sendMessage(query);
    if (!mounted) return;
    _scrollToBottom();
  }

  void _openDoctorVisitPrep() {
    final db = ref.read(databaseProvider);
    final profileId = ref.read(activeProfileIdProvider);
    final briefService = VisitBriefService(db: db, profileId: profileId);
    final brief = briefService
        .buildBrief(timeframe: _prepTimeframe)
        .copyWith(profileName: ref.read(activeProfileProvider)?.displayName);

    setState(() {
      _showingPrepScreen = true;
      _currentBrief = brief;
    });
  }

  Future<void> _showCustomUrlDialog(
    BuildContext context,
    LocalAiModelManager modelNotifier,
  ) async {
    final controller = TextEditingController();
    final c = context.sw;
    await showDialog<void>(
      context: context,
      barrierColor: c.scrim,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(c.radiusTile),
          side: c.cardSide,
        ),
        title: Text(
          'Custom model download URL',
          style: AppTypography.sheetTitle.copyWith(color: c.title),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter a direct download URL to a .litertlm model file (e.g. '
              'self-hosted server, local LAN, or signed URL):',
              style: TextStyle(fontSize: 13, height: 1.5, color: c.textSoft),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 12,
                color: c.text,
              ),
              decoration: InputDecoration(
                hintText: 'https://...',
                hintStyle: TextStyle(color: c.textMuted, fontSize: 12),
                filled: true,
                fillColor: c.field,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: c.isLight
                      ? BorderSide.none
                      : BorderSide(color: c.line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: c.focus),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: c.textSoft)),
          ),
          SwButton(
            'Start download',
            small: true,
            expand: false,
            onPressed: () {
              final url = controller.text.trim();
              if (url.isNotEmpty) {
                Navigator.pop(ctx);
                modelNotifier.startDownload(
                  allowCellular: true,
                  customUrl: url,
                );
              }
            },
          ),
        ],
      ),
    );
  }

  /// "AI for Ask": who writes answers (same choice as Privacy Center) and
  /// the Gemma model file.
  void _showAiModelSelector(BuildContext context) {
    showSwSheet<void>(
      context,
      (ctx) => Consumer(
        builder: (context, ref, _) {
          final c = context.sw;
          final chatState = ref.watch(chatNotifierProvider);
          final cloudChoice =
              ref.watch(writerPreferenceProvider) == WriterPreference.cloud;
          return SwSheet(
            title: 'AI for Ask',
            subtitle: cloudChoice
                ? 'Google AI gets the de-identified question and test '
                      'facts only. Your reports stay on this phone.'
                : 'Gemma runs on this phone; nothing is sent. Without '
                      'the model, Google AI is used if allowed.',
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: ModelAttributionBadge(engine: chatState.activeEngine),
              ),
              const SizedBox(height: 14),
              // Same choice as Privacy Center › Answers written by.
              const AnswerWriterSection(),
              const GroupTitle('On-device model'),
              _buildGemmaModelCard(context, ref, c, chatState),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGemmaModelCard(
    BuildContext context,
    WidgetRef ref,
    SwaivaColors c,
    ChatState chatState,
  ) {
    final modelState = ref.watch(localAiModelManagerProvider);
    final modelNotifier = ref.read(localAiModelManagerProvider.notifier);
    final active = chatState.activeEngine == AiInferenceEngine.gemma4LiteRt;
    final installed = modelState.status == ModelDownloadStatus.installed;

    return SwTile(
      selected: active,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconChip(
                Icons.memory_rounded,
                tone: IconChipTone.violet,
                size: 38,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Gemma 4 (2B) on this phone',
                  style: AppTypography.cardTitle.copyWith(
                    color: active && c.isLight ? c.onHighlight : c.text,
                  ),
                ),
              ),
              if (installed)
                Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: active && c.isLight ? c.onHighlight : c.textSoft,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Writes answers on your phone with LiteRT. Works offline; '
            'nothing is sent.',
            style: AppTypography.cardSub.copyWith(
              color: active && c.isLight ? c.onHighlight : c.textSoft,
            ),
          ),
          const SizedBox(height: 12),
          if (modelState.status == ModelDownloadStatus.error &&
              modelState.errorMessage != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: c.dangerBg,
                borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
                border: c.isLight ? null : Border.all(color: c.dangerBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, size: 16, color: c.dangerFg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      modelState.errorMessage!,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: c.dangerFg,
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
                backgroundColor: c.line,
                valueColor: AlwaysStoppedAnimation<Color>(c.chartLine),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    modelState.formattedProgress,
                    style: AppTypography.chip.copyWith(color: c.textMuted),
                  ),
                ),
                TextButton(
                  onPressed: modelNotifier.cancelDownload,
                  style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                  child: Text('Cancel', style: TextStyle(color: c.dangerFg)),
                ),
              ],
            ),
          ] else if (installed) ...[
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SwaivaBadge(
                      text: modelState.isSimulated
                          ? 'Installed · simulated demo model'
                          : 'Installed · 2.58 GB',
                      type: BadgeType.ok,
                      icon: Icon(
                        modelState.isSimulated
                            ? Icons.smart_toy_outlined
                            : Icons.check_circle_rounded,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SwButton.ghost(
                  'Delete',
                  icon: Icons.delete_outline,
                  small: true,
                  expand: false,
                  onPressed: () async {
                    await modelNotifier.deleteModel();
                    await ref
                        .read(chatNotifierProvider.notifier)
                        .refreshEngine();
                  },
                ),
              ],
            ),
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SwButton(
                  'Download (2.58 GB)',
                  icon: Icons.download_rounded,
                  small: true,
                  expand: false,
                  onPressed: () async {
                    await modelNotifier.startDownload(
                      allowCellular: true,
                      simulate: false,
                    );
                    Future<void>.delayed(
                      const Duration(milliseconds: 1500),
                      () => ref
                          .read(chatNotifierProvider.notifier)
                          .refreshEngine(),
                    );
                  },
                ),
                SwButton.ghost(
                  'Import .litertlm file',
                  icon: Icons.file_upload_outlined,
                  small: true,
                  expand: false,
                  onPressed: () async {
                    final result = await FilePicker.platform.pickFiles();
                    if (result != null && result.files.single.path != null) {
                      final picked = File(result.files.single.path!);
                      final ok =
                          await modelNotifier.importLocalModelFile(picked);
                      if (ok) {
                        await ref
                            .read(chatNotifierProvider.notifier)
                            .refreshEngine();
                      }
                    }
                  },
                ),
                _sheetLink(
                  c,
                  icon: Icons.speed,
                  label: 'Simulate demo (0 MB)',
                  onPressed: () async {
                    await modelNotifier.startDownload(
                      allowCellular: true,
                      simulate: true,
                    );
                    Future<void>.delayed(
                      const Duration(milliseconds: 1500),
                      () => ref
                          .read(chatNotifierProvider.notifier)
                          .refreshEngine(),
                    );
                  },
                ),
                _sheetLink(
                  c,
                  icon: Icons.link,
                  label: 'Custom URL',
                  onPressed: () =>
                      _showCustomUrlDialog(context, modelNotifier),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _sheetLink(
    SwaivaColors c, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 15, color: c.link),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: c.link,
        ),
      ),
      style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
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
    ref.listen<int>(
      visitBriefRequestProvider,
      (_, next) => _maybeOpenRequestedBrief(next),
    );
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
  // ASK (`renderAsk`): header, path banner, stream, quick chips, ask bar
  // ---------------------------------------------------------------------------
  Widget _buildAskView(BuildContext context) {
    final c = context.sw;
    final chatState = ref.watch(chatNotifierProvider);

    // Full screen: the shell hides its header and nav here. The shell's
    // Scaffold already lifts the body above the keyboard.
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAskHeader(context, chatState),
            _buildPathBanner(context, chatState),
            Expanded(
              child: chatState.messages.isEmpty && !chatState.isThinking
                  ? _buildEmptyState()
                  : _buildMessageList(chatState),
            ),
            _buildBottomInputBar(chatState),
          ],
        ),
      ),
    );
  }

  /// `.askhead`: close, title, clear history, visit brief.
  Widget _buildAskHeader(BuildContext context, ChatState chatState) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Row(
        children: [
          SwaivaIconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Close',
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/home');
              }
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ask your records',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.title,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Answers cite the report they came from',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                ),
              ],
            ),
          ),
          if (chatState.messages.isNotEmpty) ...[
            const SizedBox(width: 4),
            SwaivaIconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Clear history',
              onPressed: () =>
                  ref.read(chatNotifierProvider.notifier).clearHistory(),
            ),
          ],
          const SizedBox(width: 4),
          SwaivaIconButton(
            icon: const Icon(Icons.assignment_outlined),
            tooltip: 'Visit brief',
            onPressed: _openDoctorVisitPrep,
          ),
        ],
      ),
    );
  }

  /// `.path`: where the next answer is written. The engine badge on the
  /// right opens "AI for Ask"; so does the rest of the banner.
  Widget _buildPathBanner(BuildContext context, ChatState chatState) {
    final engine = chatState.activeEngine;
    final (tone, icon, text) = switch (engine) {
      AiInferenceEngine.gemma4LiteRt || AiInferenceEngine.builtInGeminiNano => (
        PathTone.local,
        Icons.memory_rounded,
        '${engine == AiInferenceEngine.gemma4LiteRt ? 'Gemma' : 'Gemini Nano'}'
            ' writes answers on this phone. Nothing is sent.',
      ),
      AiInferenceEngine.cloudRelayGeminiFlash => (
        PathTone.cloud,
        Icons.cloud_outlined,
        'Gemini words answers from de-identified facts. Each call is logged.',
      ),
      AiInferenceEngine.deterministicEngine => (
        PathTone.neutral,
        Icons.lock_outline_rounded,
        'Answers use templates built from your records, on this phone. '
            'Tap to add Gemma.',
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showAiModelSelector(context),
        child: PathBanner(
          tone: tone,
          icon: icon,
          text: text,
          trailing: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: ModelAttributionBadge(
                engine: engine,
                isHeaderStyle: true,
                onTap: () => _showAiModelSelector(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// `.welcome` with `.sugg` buttons.
  Widget _buildEmptyState() {
    final c = context.sw;
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 26),
          const Center(
            child: IconChip(
              Icons.auto_awesome,
              tone: IconChipTone.violet,
              size: 50,
              iconSize: 24,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Ask your health memory',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.6,
              color: c.title,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Text(
                'Questions about your labs, prescriptions and timeline. '
                'Only your records are searched.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: c.textSoft,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          for (final q in _suggestedQuestions)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: SwTile(
                onTap: () => _handleAsk(q),
                radius: c.isLight ? 18 : 14,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: Text(
                  q,
                  style: TextStyle(fontSize: 13.5, height: 1.4, color: c.text),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// `.stream`
  Widget _buildMessageList(ChatState chatState) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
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
        return const _ThinkingRow();
      },
    );
  }

  /// `.msg-u`: right-aligned, at most 82% wide.
  Widget _buildUserBubble(ChatMessageEntry msg) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Align(
        alignment: Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: 0.82,
          alignment: Alignment.centerRight,
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: c.userBubble,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(4),
                ),
              ),
              child: Text(
                msg.content,
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 14,
                  height: 1.45,
                  color: c.onUserBubble,
                ),
              ),
            ),
          ),
        ),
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
            'observationId': source.observationId,
          },
        );
      },
    );
  }

  /// `.quickchips`, `.askbar` with `.send`, and `.local-note`.
  Widget _buildBottomInputBar(ChatState chatState) {
    final c = context.sw;
    const quickChips = [
      'Sugar across last 3 reports',
      'Any abnormal tests?',
      'When was my last lipid profile?',
      'Atorvastatin details',
    ];
    final cloud =
        chatState.activeEngine == AiInferenceEngine.cloudRelayGeminiFlash;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (chatState.messages.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: quickChips.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, i) => _quickChip(c, quickChips[i]),
              ),
            ),
          if (chatState.messages.isNotEmpty) const SizedBox(height: 4),

          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: c.isLight ? c.surface : c.field,
              borderRadius: BorderRadius.circular(c.isLight ? 26 : 18),
              border: c.isLight ? null : Border.all(color: c.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promptController,
                    textInputAction: TextInputAction.send,
                    cursorColor: c.focus,
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      color: c.text,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Ask about your records…',
                      hintStyle: TextStyle(fontSize: 14, color: c.textMuted),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (_) => _handleAsk(),
                  ),
                ),
                _sendButton(c, chatState.isThinking),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Text(
              cloud
                  ? 'RECORDS STAY HERE · ONLY DE-IDENTIFIED FACTS ARE SENT'
                  : 'PRIVATE · PROCESSED ON THIS PHONE',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.6,
                color: c.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickChip(SwaivaColors c, String label) {
    final r = BorderRadius.circular(c.isLight ? 18 : 14);
    return Center(
      child: Material(
        color: c.isLight ? c.surface : c.tile,
        shape: RoundedRectangleBorder(borderRadius: r, side: c.cardSide),
        child: InkWell(
          borderRadius: r,
          onTap: () => _handleAsk(label),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Text(
                label,
                style: TextStyle(fontSize: 12, color: c.textSoft),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// `.send`: 40px rounded square on dark, a circle on light; 44px target.
  Widget _sendButton(SwaivaColors c, bool busy) {
    final shape = c.isLight
        ? const CircleBorder() as ShapeBorder
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(13));
    return Semantics(
      button: true,
      label: 'Send',
      child: Material(
        color: busy ? c.neutralBg : c.primary,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: busy ? null : () => _handleAsk(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: busy
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.neutralFg,
                      ),
                    )
                  : Icon(Icons.send_rounded, size: 18, color: c.onPrimary),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // VISIT BRIEF (`openBrief`): range tabs, paper preview, suggest, share
  // ---------------------------------------------------------------------------
  Widget _buildPrepScreenView(BuildContext context) {
    final brief = _currentBrief;
    if (brief == null) return const SizedBox.shrink();
    final c = context.sw;

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ScreenBar(
              title: 'Visit brief',
              subtitle: 'Your one-page summary for the doctor',
              onBack: () => setState(() => _showingPrepScreen = false),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildPrepTabs(c),
                    const SizedBox(height: 12),
                    _BriefPreview(brief: brief),
                    const SizedBox(height: 12),
                    SwButton.ghost(
                      _suggestingQuestions
                          ? 'Writing questions…'
                          : 'Suggest doctor questions with AI',
                      key: const ValueKey('suggest-doctor-questions'),
                      icon: Icons.auto_awesome_outlined,
                      onPressed: _suggestingQuestions
                          ? null
                          : () => _suggestDoctorQuestions(brief),
                    ),
                  ],
                ),
              ),
            ),
            SwDock(
              children: [
                SwButton(
                  'Share PDF',
                  key: const ValueKey('share-brief'),
                  icon: Icons.ios_share_rounded,
                  onPressed: () => _shareBriefPdf(brief),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// `.tabs`: the brief's time range.
  Widget _buildPrepTabs(SwaivaColors c) {
    const tabs = [
      (BriefTimeframe.last3Months, '3 months'),
      (BriefTimeframe.last6Months, '6 months'),
      (BriefTimeframe.last1Year, '1 year'),
      (BriefTimeframe.allTime, 'All time'),
    ];
    return Row(
      children: [
        for (var i = 0; i < tabs.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: _buildPrepTab(c, tabs[i].$1, tabs[i].$2)),
        ],
      ],
    );
  }

  Widget _buildPrepTab(SwaivaColors c, BriefTimeframe tf, String label) {
    final isSelected = _prepTimeframe == tf;
    final r = BorderRadius.circular(c.isLight ? 22 : 12);
    return Material(
      color: isSelected
          ? c.primary
          : (c.isLight ? c.surface : Colors.transparent),
      shape: RoundedRectangleBorder(
        borderRadius: r,
        side: c.isLight
            ? BorderSide.none
            : BorderSide(color: isSelected ? c.primary : c.line),
      ),
      child: InkWell(
        borderRadius: r,
        onTap: () {
          setState(() => _prepTimeframe = tf);
          _openDoctorVisitPrep();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? c.onPrimary : c.textSoft,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The PDF is made on the phone and shared as a copy through the share
  /// sheet; no server is involved.
  Future<void> _shareBriefPdf(VisitBriefData brief) async {
    try {
      final db = ref.read(databaseProvider);
      final profileId = ref.read(activeProfileIdProvider);
      final file = await VisitBriefService(db: db, profileId: profileId)
          .exportPdfToFile(brief);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: 'Visit brief',
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not share the visit brief.')),
        );
      }
    }
  }

  /// Up to three AI questions. Everyday phones need the visit_brief switch
  /// (notice on first use); flagships write them with Gemma on the phone.
  Future<void> _suggestDoctorQuestions(VisitBriefData brief) async {
    final profileId = ref.read(activeProfileIdProvider);
    final isFlagship = await ref
        .read(isFlagshipProvider.future)
        .catchError((Object _) => false);
    final cloudReady = ref.read(cloudAvailabilityProvider).isReady &&
        ref.read(cloudConfigSourceProvider).current.cloudEnabled;
    if (!isFlagship) {
      final granted = cloudReady &&
          mounted &&
          await ensureCloudConsent(
            context,
            ref,
            profileId: profileId,
            purpose: ConsentPurpose.visitBrief,
          );
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(cloudReady
                ? 'AI questions are off. Turn on "Visit brief" in Privacy Center.'
                : 'AI questions are not available in this build.'),
          ));
        }
        return;
      }
    }
    setState(() => _suggestingQuestions = true);
    try {
      final questions = await DoctorQuestions(
        db: ref.read(databaseProvider),
        selector: ref.read(writerSelectorProvider),
      ).generate(profileId, brief);
      if (!mounted) return;
      setState(() => _currentBrief = brief.copyWith(aiQuestions: questions));
      if (questions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'No AI questions this time. The brief already lists questions built from your results.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _suggestingQuestions = false);
    }
  }
}

/// `.thinking`: three pulsing dots and a short line.
class _ThinkingRow extends StatefulWidget {
  const _ThinkingRow();

  @override
  State<_ThinkingRow> createState() => _ThinkingRowState();
}

class _ThinkingRowState extends State<_ThinkingRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) {
                // Each dot dims at mid-cycle, 150 ms after the previous one.
                final t = (_pulse.value - i * 0.15) % 1.0;
                final opacity = 1 - 0.75 * (1 - (2 * t - 1).abs());
                return Opacity(
                  opacity: opacity,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: c.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              'Finding facts in your records…',
              style: TextStyle(fontSize: 12.5, color: c.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

// Fixed "printed page" colours for the visit brief preview. The preview is
// the PDF the doctor gets, so it stays white paper with dark ink in both
// themes (theme exception, see RESTYLE brief rule 2).
const _pdfPaper = Color(0xFFFFFFFF);
const _pdfInk = Color(0xFF1F3447);
const _pdfMuted = Color(0xFF60798D);
const _pdfFaint = Color(0xFF6B7F90);
const _pdfRule = Color(0xFFE6EDF2);
const _pdfAi = Color(0xFF6F59A0);
const _pdfHigh = Color(0xFF93451B);
const _pdfLow = Color(0xFF5B4BC4);

/// `.pdf`: an on-screen preview of the one-page brief.
class _BriefPreview extends StatelessWidget {
  final VisitBriefData brief;
  const _BriefPreview({required this.brief});

  static final _date = DateFormat('d MMM yyyy');

  static String _rangeLabel(BriefTimeframe tf) => switch (tf) {
    BriefTimeframe.last3Months => 'Last 3 months',
    BriefTimeframe.last6Months => 'Last 6 months',
    BriefTimeframe.last1Year => 'Last year',
    BriefTimeframe.allTime => 'All time',
  };

  String _fmt(int ms) => _date.format(DateTime.fromMillisecondsSinceEpoch(ms));

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _pdfPaper,
        borderRadius: BorderRadius.circular(c.isLight ? 14 : 10),
        boxShadow: [
          BoxShadow(color: c.shadow, blurRadius: 30, offset: const Offset(0, 10)),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 12.5,
          height: 1.45,
          color: _pdfInk,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            _h4('Results outside the printed range'),
            if (brief.abnormalObservations.isEmpty)
              _none(
                brief.abnormalTrends.isEmpty
                    ? 'None in this period.'
                    : 'No single result outside the range in this period.',
              )
            else
              for (final obs in brief.abnormalObservations) _resultRow(obs),
            _h4('Medicines on prescriptions'),
            if (brief.medications.isEmpty)
              _none('No prescriptions added.')
            else
              for (final m in brief.medications) _medRow(m),
            _h4('Questions for the doctor'),
            for (var i = 0; i < brief.clarifyingQuestions.length; i++)
              _numbered(i + 1, brief.clarifyingQuestions[i]),
            // AI questions (visit_brief consent on everyday phones; on the
            // phone on flagships), checked and cited.
            if (brief.aiQuestions.isNotEmpty)
              Column(
                key: const ValueKey('ai-doctor-questions'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < brief.aiQuestions.length; i++)
                    _numbered(
                      brief.clarifyingQuestions.length + i + 1,
                      brief.aiQuestions[i],
                    ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Suggested by AI from these results · check with your '
                      'own questions',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _pdfAi,
                      ),
                    ),
                  ),
                ],
              ),
            Container(
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _pdfRule)),
              ),
              child: const Text(
                AppConstants.generalSafetyDisclaimer,
                style: TextStyle(fontSize: 11, color: _pdfFaint),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.only(bottom: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _pdfInk, width: 2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  brief.profileName ?? 'Visit brief',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Visit brief · prepared ${_fmt(brief.generatedAt)}',
                  style: const TextStyle(fontSize: 11, color: _pdfMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _rangeLabel(brief.timeframe),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11, color: _pdfMuted),
          ),
        ],
      ),
    );
  }

  Widget _h4(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontFamily: AppTypography.fontMono,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 1,
        color: _pdfMuted,
      ),
    ),
  );

  Widget _none(String text) =>
      Text(text, style: const TextStyle(color: _pdfFaint));

  Widget _row({required Widget left, required Widget right}) => Container(
    padding: const EdgeInsets.symmetric(vertical: 6),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _pdfRule)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 10),
        right,
      ],
    ),
  );

  Widget _resultRow(ObservationEntry obs) {
    final high = obs.abnormalFlag == AbnormalFlag.high;
    final range = obs.refRangeRaw;
    return _row(
      left: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            obs.rawTestName,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (range != null && range.isNotEmpty)
            Text(
              'Range $range ${obs.unit ?? ''}'.trim(),
              style: const TextStyle(fontSize: 11, color: _pdfMuted),
            ),
        ],
      ),
      right: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${obs.valueText} ${obs.unit ?? ''}'.trim(),
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 11.5,
            ),
          ),
          Text(
            '${obs.abnormalFlag.name.toUpperCase()} · ${_fmt(obs.observedAt)}',
            style: TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 11,
              color: high ? _pdfHigh : _pdfLow,
            ),
          ),
        ],
      ),
    );
  }

  Widget _medRow(MedicationEntry m) {
    return _row(
      left: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${m.drugNameRaw} ${m.dosage ?? 'dosage unstated'}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (m.frequency != null && m.frequency!.isNotEmpty)
            Text(
              m.frequency!,
              style: const TextStyle(fontSize: 11, color: _pdfMuted),
            ),
        ],
      ),
      right: Text(
        'from ${_fmt(m.prescribedAt)}',
        style: const TextStyle(
          fontFamily: AppTypography.fontMono,
          fontSize: 11.5,
        ),
      ),
    );
  }

  Widget _numbered(int n, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 18, child: Text('$n.')),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
