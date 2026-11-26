import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../app/theme/swaiva_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../features/family/presentation/family_providers.dart';
import '../../shared/widgets/sw_components.dart';
import 'app_menu_drawer.dart';
import '../../core/ai/local_document_extractor.dart';
import '../../features/vault/presentation/document_ingestion_service.dart';
import '../../features/vault/presentation/vault_providers.dart';
import '../../shared/widgets/swaiva_icon_button.dart';
import '../../features/extraction/presentation/report_read_flow.dart';

/// Top-level shell (Emerald, D-052): header with the menu and the
/// family-alerts bell, the icon nav, the floating add button, the menu
/// drawer and the add-record sheet.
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$totalIngested file(s) saved')));
    }
  }

  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final currentIndex = widget.navigationShell.currentIndex;

    // Ask (3) is full screen: no header, nav or add button over its input.
    final onAsk = currentIndex == 3;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: c.ground,
      drawer: AppMenuDrawer(
        onFamily: () => context.push('/family'),
        onPrivacy: () => widget.navigationShell.goBranch(4),
        onSendLog: () => context.push('/audit-history'),
      ),
      drawerScrimColor: c.scrim,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                if (!onAsk) _buildHeader(context),
                Expanded(child: widget.navigationShell),
              ],
            ),
            if (!onAsk) ...[
              Positioned(
                left: 16,
                right: 16,
                bottom: 20,
                child: _buildBottomNav(currentIndex),
              ),
              Positioned(right: 20, bottom: 100, child: _buildFab(context)),
            ],
          ],
        ),
      ),
    );
  }

  /// Header: menu button and wordmark on the left, the family-alerts bell
  /// (with an unread dot) on the right, a fading hairline under it.
  Widget _buildHeader(BuildContext context) {
    final c = context.sw;
    final unread = ref
        .watch(familyInboxProvider)
        .where((e) => !e.isRead)
        .length;
    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
            child: Row(
              children: [
                Tooltip(
                  message: 'Menu',
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: InkWell(
                      key: const Key('shell-menu'),
                      customBorder: const CircleBorder(),
                      onTap: () => _scaffoldKey.currentState?.openDrawer(),
                      child: Icon(Icons.menu_rounded, size: 24, color: c.text),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Semantics(
                  button: true,
                  label: 'Swaiva home',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => widget.navigationShell.goBranch(0),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        'SWAIVA',
                        style: AppTypography.wordmark.copyWith(color: c.title),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                SwaivaIconButton(
                  icon: const Icon(Icons.notifications_none_rounded),
                  tooltip: unread > 0
                      ? 'Family alerts, $unread unread'
                      : 'Family alerts',
                  badge: unread > 0,
                  onPressed: () => context.push('/family'),
                ),
              ],
            ),
          ),
          const Positioned(
            left: 20,
            right: 20,
            bottom: 0,
            child: SwFadeDivider(),
          ),
        ],
      ),
    );
  }

  /// The 56x56 add button, floating above the nav on the right.
  Widget _buildFab(BuildContext context) {
    final c = context.sw;
    final r = BorderRadius.circular(16);
    return Semantics(
      button: true,
      label: 'Add a record',
      excludeSemantics: true,
      child: Container(
        key: const Key('shell-add'),
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          borderRadius: r,
          color: c.fabBg,
          boxShadow: c.fabShadow,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: r,
            onTap: () => _openAddRecordSheet(context),
            child: Center(child: Icon(Icons.add, color: c.fabFg, size: 26)),
          ),
        ),
      ),
    );
  }

  /// The icon nav: a card-coloured bar (radius 10) with five 48x48 icon
  /// buttons; the active one sits on an accent-tint square. Labels are
  /// semantics and tooltips only (the design shows no text).
  Widget _buildBottomNav(int currentIndex) {
    final c = context.sw;
    const items = [
      _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
      _NavItem(Icons.view_timeline_outlined, Icons.view_timeline, 'Timeline'),
      _NavItem(Icons.folder_open_outlined, Icons.folder_rounded, 'Records'),
      _NavItem(Icons.auto_awesome_outlined, Icons.auto_awesome, 'Ask'),
      _NavItem(Icons.person_outline_rounded, Icons.person_rounded, 'You'),
    ];
    return Container(
      key: const Key('shell-nav'),
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: c.navBg,
        borderRadius: BorderRadius.circular(c.radiusTile),
        boxShadow: c.cardShadow,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < items.length; i++)
            _navButton(items[i], i, currentIndex == i),
        ],
      ),
    );
  }

  Widget _navButton(_NavItem item, int index, bool selected) {
    final c = context.sw;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        child: InkWell(
          key: Key('nav-${item.label.toLowerCase()}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => widget.navigationShell.goBranch(
            index,
            initialLocation: index == widget.navigationShell.currentIndex,
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: selected ? c.navActiveBg : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              selected ? item.selectedIcon : item.icon,
              size: 24,
              color: selected ? c.navActiveFg : c.navFg,
            ),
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
