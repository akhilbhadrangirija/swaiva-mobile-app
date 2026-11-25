import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../app/theme/swaiva_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/ai/local_document_extractor.dart';
import '../../features/vault/presentation/document_ingestion_service.dart';
import '../../features/vault/presentation/vault_providers.dart';
import '../../shared/widgets/swaiva_icon_button.dart';
import '../../shared/widgets/swaiva_logo.dart';
import '../../features/extraction/presentation/report_read_flow.dart';

/// Top-level application shell with custom HTML-matching Header,
/// Greeting bar, Floating Bottom Navigation, and Ingestion Action Sheet.
class AppShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  StreamSubscription<List<SharedMediaFile>>? _intentSub;

  @override
  void initState() {
    super.initState();
    _initShareIntent();
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  void _initShareIntent() {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        ReceiveSharingIntent.instance
            .getInitialMedia()
            .then((files) {
              if (files.isNotEmpty) {
                _handleIncomingSharedFiles(files);
                ReceiveSharingIntent.instance.reset();
              }
            })
            .catchError((_) {});

        _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen((
          files,
        ) {
          if (files.isNotEmpty) {
            _handleIncomingSharedFiles(files);
            ReceiveSharingIntent.instance.reset();
          }
        }, onError: (_) {});
      } catch (_) {}
    }
  }

  Future<void> _handleIncomingSharedFiles(List<SharedMediaFile> files) async {
    final repo = ref.read(documentVaultRepositoryProvider);
    final db = ref.read(databaseProvider);
    final dict = await ref.read(biomarkerDictionaryProvider.future);
    final extractor = LocalDocumentExtractor(dictionary: dict);

    int totalIngested = 0;
    for (final f in files) {
      final file = File(f.path);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        final isPdf = f.path.toLowerCase().endsWith('.pdf');
        final title = f.path.split(Platform.pathSeparator).last;
        final doc = await repo.ingestBytes(
          bytes: bytes,
          title: title,
          mimeType: isPdf ? 'application/pdf' : 'image/jpeg',
          reportDate: DateTime.now().millisecondsSinceEpoch,
        );
        try {
          final handled = mounted
              ? await ReportReadFlow.runIfNotFlagship(
                  context,
                  ref,
                  doc: doc,
                  bytes: bytes,
                  profileId: repo.profileId,
                )
              : null;
          if (handled == null) {
            await extractor.extractAndSaveDocument(
              docId: doc.id,
              bytes: bytes,
              mimeType: doc.mimeType,
              db: db,
              profileId: repo.profileId,
            );
          }
        } catch (_) {}
        totalIngested++;
      }
    }

    if (totalIngested > 0 && mounted) {
      ref.read(documentListProvider.notifier).refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$totalIngested shared record(s) encrypted into vault!',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final currentIndex = widget.navigationShell.currentIndex;
    final now = DateTime.now();
    final dateStr =
        '${DateFormat('EEEE').format(now)} · ${DateFormat('d MMMM').format(now)}'
            .toUpperCase();

    // Ask (3) is full screen: no header, nav or add button over its input.
    final onAsk = currentIndex == 3;
    // Both themes: the add button sits left of the pill nav on every tab
    // but Ask. Only the colours differ by theme.
    final showFab = !onAsk;

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                if (!onAsk) ...[_buildHeader(context), _buildGreeting(dateStr)],
                Expanded(child: widget.navigationShell),
              ],
            ),
            if (showFab)
              Positioned(left: 14, bottom: 12, child: _buildFab(context)),
            if (!onAsk)
              Positioned(
                left: 82,
                right: 14,
                bottom: 12,
                child: _buildBottomNav(currentIndex),
              ),
          ],
        ),
      ),
    );
  }

  /// `.header`: brand on the left, Privacy Center and alerts on the right.
  Widget _buildHeader(BuildContext context) {
    final c = context.sw;
    return Container(
      height: 70,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(
            button: true,
            label: 'Swaiva home',
            child: InkWell(
              onTap: () => widget.navigationShell.goBranch(0),
              borderRadius: BorderRadius.circular(12),
              child: Row(
                children: [
                  SwaivaLogo(size: 30, color: c.title),
                  const SizedBox(width: 9),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'swaiva',
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.76,
                          height: 0.85,
                          color: c.title,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'PRIVATE HEALTH MEMORY',
                        style: TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 7,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.91,
                          height: 1,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              SwaivaIconButton(
                icon: const Icon(Icons.notifications_none_rounded),
                tooltip: 'Family alerts',
                onPressed: () => context.push('/family'),
              ),
              const SizedBox(width: 4),
              SwaivaIconButton(
                icon: const Icon(Icons.shield_outlined),
                tooltip: 'Privacy Center',
                onPressed: () => widget.navigationShell.goBranch(4),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// `.greeting`: time-of-day greeting and the date.
  Widget _buildGreeting(String dateStr) {
    final c = context.sw;
    final db = ref.watch(databaseProvider);
    final name = db.getSetting('user_profile_name') ?? 'Alex';
    final hour = DateTime.now().hour;
    final part = hour < 12
        ? 'morning'
        : hour < 17
        ? 'afternoon'
        : 'evening';

    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 4, 19, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              'Good $part, $name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: c.textSoft),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            dateStr,
            style: AppTypography.eyebrow.copyWith(
              letterSpacing: 1.0,
              color: c.isLight ? c.textSoft : c.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  /// `.fab`: the 58x66 add button left of the pill nav (blue on dark, ink
  /// on light).
  Widget _buildFab(BuildContext context) {
    final c = context.sw;
    const w = 58.0;
    const h = 66.0;
    final r = BorderRadius.circular(22);
    return Semantics(
      button: true,
      label: 'Add a record',
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: c.fabGradient,
          ),
          boxShadow: [
            BoxShadow(
              color: c.shadow,
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
            if (!c.isLight)
              const BoxShadow(color: Color(0x4D6FB1FF), blurRadius: 24),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: r,
            onTap: () => _openAddRecordSheet(context),
            child: Center(child: Icon(Icons.add, color: c.fabFg, size: 24)),
          ),
        ),
      ),
    );
  }

  /// `.bottom-nav`: the pill nav with a filled pill behind the active item.
  /// Same shape in both themes; dark's bar is translucent, so it blurs what
  /// scrolls under it.
  Widget _buildBottomNav(int currentIndex) {
    final c = context.sw;
    const items = [
      _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
      _NavItem(Icons.adjust_rounded, Icons.adjust_rounded, 'Timeline'),
      _NavItem(Icons.trending_up_rounded, Icons.trending_up_rounded, 'Trends'),
      _NavItem(Icons.auto_awesome_outlined, Icons.auto_awesome, 'Ask'),
      _NavItem(Icons.person_outline_rounded, Icons.person_rounded, 'You'),
    ];
    final radius = BorderRadius.circular(26);

    final bar = Container(
      height: 66,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: c.navBg,
        borderRadius: radius,
        border: Border.all(color: c.navBorder),
        boxShadow: [
          BoxShadow(
            color: c.shadow,
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(child: _navButton(items[i], i, currentIndex == i)),
        ],
      ),
    );

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: bar,
      ),
    );
  }

  Widget _navButton(_NavItem item, int index, bool selected) {
    final c = context.sw;
    final fg = selected ? c.navActiveFg : c.navFg;
    final icon = Icon(
      selected ? item.selectedIcon : item.icon,
      size: 20,
      color: fg,
    );
    final label = Text(
      item.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: AppTypography.fontSans,
        fontSize: 11,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        color: fg,
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => widget.navigationShell.goBranch(
          index,
          initialLocation: index == widget.navigationShell.currentIndex,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: selected ? c.navActiveBg : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [icon, const SizedBox(height: 3), label],
          ),
        ),
      ),
    );
  }

  void _openAddRecordSheet(BuildContext context) {
    DocumentIngestionService.showAddRecordSheet(
      context: context,
      ref: ref,
      onDone: () {
        if (mounted) {
          widget.navigationShell.goBranch(1);
        }
      },
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _NavItem(this.icon, this.selectedIcon, this.label);
}
