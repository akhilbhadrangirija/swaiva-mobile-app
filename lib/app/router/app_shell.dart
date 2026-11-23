import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/ai/local_document_extractor.dart';
import '../../features/vault/presentation/document_ingestion_service.dart';
import '../../features/vault/presentation/vault_providers.dart';
import '../../shared/widgets/swaiva_icon_button.dart';
import '../../shared/widgets/swaiva_logo.dart';
import '../../features/extraction/presentation/report_read_flow.dart';
import '../../features/profiles/presentation/active_profile_provider.dart';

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
        ReceiveSharingIntent.instance.getInitialMedia().then((files) {
          if (files.isNotEmpty) {
            _handleIncomingSharedFiles(files);
            ReceiveSharingIntent.instance.reset();
          }
        }).catchError((_) {});

        _intentSub =
            ReceiveSharingIntent.instance.getMediaStream().listen((files) {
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
          content: Text('$totalIngested shared record(s) encrypted into vault!'),
          backgroundColor: AppColors.soft,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = widget.navigationShell.currentIndex;
    final now = DateTime.now();
    final dayOfWeek = DateFormat('EEEE').format(now).toUpperCase();
    final dayMonth = DateFormat('d MMMM').format(now).toUpperCase();
    final dateStr = '$dayOfWeek · $dayMonth';

    // Show FAB on Home (0) and Timeline/Memory (1) tabs
    final showFab = currentIndex == 0 || currentIndex == 1;

    // Hide navbar while on Ask & Prep (3) because navbar overlays the input box
    final showBottomNav = currentIndex != 3;

    // Hide top header and greeting bar while on Ask & Prep (3)
    final showHeader = currentIndex != 3;

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                if (showHeader) ...[
                  // 1. Top Header: Brand on left, Shield and Bell on right
                  _buildHeader(context),

                  // 2. Greeting Bar: "Good morning, Alex" + "TUESDAY · 24 MARCH"
                  _buildGreeting(dateStr),
                ],

                // 3. Main Navigation Shell Content
                Expanded(child: widget.navigationShell),
              ],
            ),

            // 4. Floating Action Button (FAB)
            if (showFab)
              Positioned(right: 22, bottom: 96, child: _buildFab(context)),

            // 5. Floating Bottom Navigation Bar
            if (showBottomNav)
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: _buildBottomNav(currentIndex),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Brand button -> navigates to Home
          InkWell(
            onTap: () => widget.navigationShell.goBranch(0),
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            child: const Row(
              children: [
                SwaivaLogo(size: 32, color: Color(0xFFEEF7FF)),
                SizedBox(width: 9),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Swaiva',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.8,
                        height: 1.0,
                        color: Color(0xFFEEF7FF),
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'PRIVATE HEALTH MEMORY',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 7,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.9,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Header Actions: Privacy Shield & Notifications
          Row(
            children: [
              SwaivaIconButton(
                icon: const Icon(Icons.shield_outlined, size: 18),
                tooltip: 'Privacy & Vault Center',
                onPressed: () {
                  widget.navigationShell.goBranch(4);
                },
              ),
              const SizedBox(width: 8),
              SwaivaIconButton(
                icon: const Icon(Icons.notifications_none_rounded, size: 18),
                tooltip: 'Notifications',
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'All data is private and encrypted on-device.',
                      ),
                      duration: Duration(seconds: 2),
                      backgroundColor: AppColors.soft,
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGreeting(String dateStr) {
    final db = ref.watch(databaseProvider);
    final userName = db.getSetting('user_profile_name') ?? 'Alex';
    final active = ref.watch(activeProfileProvider);
    final greeting = active != null && active.isParent
        ? "Viewing ${active.displayName}'s records"
        : 'Good morning, $userName';

    return Padding(
      padding: const EdgeInsets.fromLTRB(21, 2, 21, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            greeting,
            style: const TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 14,
              color: AppColors.softText,
            ),
          ),
          Text(
            dateStr,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 9,
              fontWeight: FontWeight.w500,
              letterSpacing: 1.08,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFab(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(19),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.blue, Color(0xFF8FB9F5)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x73000000),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
          BoxShadow(color: Color(0x4D6FB1FF), blurRadius: 24, spreadRadius: 1),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(19),
          onTap: () => _openAddRecordSheet(context),
          child: const Center(
            child: Icon(Icons.add, color: AppColors.ink, size: 26),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNav(int currentIndex) {
    final navItems = [
      _NavItem(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: 'Home',
      ),
      _NavItem(
        icon: Icons.history_edu_outlined,
        selectedIcon: Icons.history_edu_rounded,
        label: 'Timeline',
      ),
      _NavItem(
        icon: Icons.auto_graph_outlined,
        selectedIcon: Icons.auto_graph_rounded,
        label: 'Trends',
      ),
      _NavItem(
        icon: Icons.auto_awesome_outlined,
        selectedIcon: Icons.auto_awesome_rounded,
        label: 'Ask & Prep',
      ),
      _NavItem(
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        label: 'You',
      ),
    ];

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 70,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xE60F1821), // rgba(15, 24, 33, 0.9)
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0x2BCADDEF), width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 30,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: Row(
            children: List.generate(navItems.length, (index) {
              final isSelected = currentIndex == index;
              final item = navItems[index];

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    onTap: () {
                      widget.navigationShell.goBranch(
                        index,
                        initialLocation: index == currentIndex,
                      );
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        vertical: 5,
                        horizontal: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(
                                0x266FB1FF,
                              ) // rgba(111, 177, 255, 0.15)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0x216FB1FF)
                              : Colors.transparent,
                          width: 1,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isSelected ? item.selectedIcon : item.icon,
                            size: 19,
                            color: isSelected
                                ? AppColors.blue
                                : const Color(0xFF6F8190),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppColors.blue
                                  : const Color(0xFF6F8190),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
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

  _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}
