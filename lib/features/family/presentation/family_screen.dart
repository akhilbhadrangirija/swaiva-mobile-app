import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/profile_entry.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../consent/domain/purpose_copy.dart';
import '../../consent/presentation/consent_notice_sheet.dart';
import '../../consent/presentation/consent_providers.dart';
import '../../demo/demo_seed.dart';
import '../../extraction/domain/draft_saver.dart';
import '../../extraction/presentation/draft_review_screen.dart';
import '../../vault/presentation/vault_providers.dart';
import '../data/family_backend.dart';
import '../data/family_local_store.dart';
import '../domain/alert_service.dart';
import '../domain/pairing_service.dart';
import 'family_providers.dart';
import 'invite_sheet.dart';
import 'pair_scan_screen.dart';

/// Pairing and family alerts (pairing demo plan): pair by QR, the "Share
/// alerts" switch, and the inbox of alerts from the paired phone.
class FamilyScreen extends ConsumerStatefulWidget {
  const FamilyScreen({super.key});

  static const String invalidCode = 'This code is invalid or expired';
  static const String notEmergency =
      'Swaiva is not an emergency service. In an emergency, call your local '
      'emergency number.';

  @override
  ConsumerState<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends ConsumerState<FamilyScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await FamilyStartup.syncInbox(ref);
      if (mounted) ref.read(familyInboxProvider.notifier).markAllRead();
    });
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } on AlreadyPaired {
      _say('Already paired. Unpair first.');
    } on FamilyUnavailable {
      _say('Needs internet. Try again.');
    } on InviteInvalid {
      _say(FamilyScreen.invalidCode);
    } catch (_) {
      _say('Something went wrong.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _afterPaired(LocalPair? pair) async {
    ref.read(familyPairProvider.notifier).refresh();
    if (pair == null || !mounted) return;
    _say('Paired');
    await _askName();
  }

  Future<void> _invite() => _run(() async {
    await ref.read(familyPushProvider)?.requestPermission();
    final invite = await ref.read(pairingServiceProvider)!.createInvite();
    if (!mounted) return;
    await _afterPaired(await InviteSheet.show(context, invite));
  });

  Future<void> _scan() => _run(() async {
    await ref.read(familyPushProvider)?.requestPermission();
    if (!mounted) return;
    final scanned = await PairScanScreen.open(context);
    if (scanned == null) return;
    final pair = await ref.read(pairingServiceProvider)!.join(scanned);
    await _afterPaired(pair);
  });

  Future<void> _askName() async {
    final pair = ref.read(familyPairProvider);
    final controller = TextEditingController(text: pair?.peerName ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('What do you call them?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('peer-name'),
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'For example, Amma'),
            ),
            const SizedBox(height: 8),
            Text(
              'Only on this phone · never sent to Firebase',
              style: TextStyle(fontSize: 12, color: ctx.sw.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Skip'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      ref.read(familyPairProvider.notifier).rename(name);
    }
  }

  Future<void> _unpair() async {
    final pair = ref.read(familyPairProvider);
    if (pair == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Unpair from ${pair.displayName}?'),
        content: const Text(
          'Both phones forget the pair. Alerts in your inbox stay on this '
          'phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            key: const ValueKey('unpair-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unpair'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await ref.read(pairingServiceProvider)!.unpair();
      ref.read(familyPairProvider.notifier).refresh();
      _say('Unpaired');
    });
  }

  Future<void> _setSharing(bool on) async {
    final repo = ref.read(consentRepositoryProvider);
    if (on) {
      await ConsentNoticeSheet.show(
        context,
        profileId: ProfileIds.self,
        purpose: ConsentPurpose.shareAlerts,
      );
    } else {
      repo.revoke(ProfileIds.self, ConsentPurpose.shareAlerts);
    }
    if (mounted) setState(() {});
  }

  /// Demo: the fictional follow-up report (fasting glucose 110 mg/dL) goes
  /// through the normal review screen, then is saved like any report.
  Future<void> _saveDemoReport() => _run(() async {
    final db = ref.read(databaseProvider);
    final (doc, drafts) = await DemoSeed.stageAlertReport(
      db: db,
      vault: ref.read(encryptedVaultProvider),
    );
    if (!mounted) return;
    final result = await Navigator.of(context).push<DraftReviewResult>(
      MaterialPageRoute(
        builder: (_) => DraftReviewScreen(
          initialRows: drafts,
          initialReportDate: DateTime.fromMillisecondsSinceEpoch(
            doc.reportDate!,
          ),
          reportTitle: doc.title,
          banner: const DraftBanner(
            label: 'Demo report',
            detail:
                'Fictional demo report. Check the rows, then save. Saving '
                'sends a family alert if "Share alerts" is on.',
          ),
        ),
      ),
    );
    if (result == null) {
      db.deleteDocument(doc.id, profileId: ProfileIds.self);
      return;
    }
    final dict = await ref.read(biomarkerDictionaryProvider.future);
    DraftSaver(db: db, dictionary: dict).save(
      profileId: ProfileIds.self,
      docId: doc.id,
      drafts: result.rows,
      observedAt: result.reportDate.millisecondsSinceEpoch,
    );
    ref.read(documentListProvider.notifier).refresh();
    final outcome = await notifyFamilyOfSavedReport(ref, doc.id);
    final name = ref.read(familyPairProvider)?.displayName;
    _say(_outcomeText(outcome, name));
  });

  static String _outcomeText(AlertOutcome? outcome, String? name) {
    if (outcome == null) return 'Saved. Alert not sent.';
    if (outcome.sent) return 'Saved. Alert sent to $name.';
    return switch (outcome.skipped!) {
      AlertSkip.sharingOff => 'Saved. Sharing is off.',
      AlertSkip.notPaired => 'Saved. Not paired.',
      AlertSkip.nothingOutOfRange => 'Saved. Nothing out of range.',
      AlertSkip.featureOff => 'Saved. Alerts are off.',
      AlertSkip.noAccount => 'Saved. Offline, no alert sent.',
    };
  }

  void _showAbout() => showSwInfo(
    context,
    title: 'Family alerts',
    points: const [
      SwInfoPoint(
        icon: Icons.notifications_outlined,
        text: PurposeCopy.alertsLine,
      ),
      SwInfoPoint(
        icon: Icons.qr_code_2,
        text: 'One phone shows a code, the other scans it.',
      ),
      SwInfoPoint(
        icon: Icons.timer_outlined,
        text: 'A code works once and expires after 10 minutes.',
      ),
    ],
  );

  void _showShareInfo(String name) => showSwInfo(
    context,
    title: 'Share alerts',
    points: [
      SwInfoPoint(
        icon: Icons.notifications_outlined,
        text:
            'When you save a report with a result outside its printed range, '
            '$name gets an alert.',
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final ready = ref.watch(cloudAvailabilityProvider).isReady;
    final config = ref.watch(cloudConfigSourceProvider).current;
    final pair = ref.watch(familyPairProvider);
    final inbox = ref.watch(familyInboxProvider);
    final sharing = ref
        .watch(consentRepositoryProvider)
        .isGranted(ProfileIds.self, ConsentPurpose.shareAlerts);

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(
          children: [
            ScreenBar(
              title: 'Family alerts',
              actions: [
                SwInfoButton(onTap: _showAbout, tooltip: 'About family alerts'),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  if (ready && config.pairingEnabled && pair != null)
                    _PairedHeader(name: pair.displayName),
                  if (!ready || !config.pairingEnabled)
                    SwTile(
                      radius: c.radiusTile,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const IconChip(Icons.cloud_off_outlined),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              !ready
                                  ? 'Not available in this build'
                                  : 'Switched off for this build',
                              key: const ValueKey('family-unavailable'),
                              style: AppTypography.cardTitle.copyWith(
                                color: c.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (pair == null)
                    ..._pairChoices(c)
                  else
                    ..._pairedSection(
                      c,
                      pair,
                      sharing,
                      config.alertsEnabled,
                      inbox,
                    ),
                  GroupTitle(
                    pair == null
                        ? 'Alerts'
                        : "Alerts from ${pair.displayName}'s phone",
                  ),
                  if (inbox.isEmpty)
                    const EmptyState(
                      icon: Icons.notifications_none_rounded,
                      title: 'No alerts yet',
                    )
                  else
                    _AlertList(entries: inbox),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
                    child: Text(
                      FamilyScreen.notEmergency,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: c.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Not paired yet: two cards, show a code or scan one.
  List<Widget> _pairChoices(SwaivaColors c) => [
    SwCardGrid(
      children: [
        SwActionCard(
          key: const ValueKey('family-invite'),
          icon: Icons.qr_code_2,
          label: 'Show code',
          onTap: _busy ? null : _invite,
        ),
        SwActionCard(
          key: const ValueKey('family-scan'),
          icon: Icons.qr_code_scanner,
          tone: IconChipTone.violet,
          label: 'Scan code',
          onTap: _busy ? null : _scan,
        ),
      ],
    ),
    const SizedBox(height: 10),
    const Align(
      alignment: Alignment.centerLeft,
      child: SwStatusChip(
        'Code works once · 10 min',
        icon: Icons.timer_outlined,
      ),
    ),
  ];

  /// Paired: who (indigo card), what the other phone sees, the "Share
  /// alerts" switch, the demo report and Unpair.
  List<Widget> _pairedSection(
    SwaivaColors c,
    LocalPair pair,
    bool sharing,
    bool alertsEnabled,
    List<InboxEntry> inbox,
  ) => [
    const SizedBox(height: 16),
    _PairCard(pair: pair, inbox: inbox, onRename: _askName),
    const SizedBox(height: 14),
    Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.familyBg,
        borderRadius: BorderRadius.circular(c.radiusCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: c.familyFg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${pair.displayName} gets the test name and whether it was '
              'above or below range. Values, reports and your name stay on '
              'your phone.',
              style: TextStyle(fontSize: 13, height: 1.4, color: c.familyFg),
            ),
          ),
        ],
      ),
    ),
    GroupTitle('What you share with ${pair.displayName}'),
    SwToggleCard(
      icon: Icons.notifications_outlined,
      title: 'Share alerts',
      meta: alertsEnabled ? null : 'Off for this build',
      value: sharing,
      switchKey: const ValueKey('share-alerts-switch'),
      onInfo: () => _showShareInfo(pair.displayName),
      onChanged: alertsEnabled && !_busy ? _setSharing : null,
    ),
    const SizedBox(height: 8),
    SwListCard(
      key: const ValueKey('family-demo-report'),
      icon: Icons.science_outlined,
      iconTone: IconChipTone.violet,
      title: 'Demo report',
      meta: '110 mg/dL · fictional',
      showChevron: true,
      onTap: _busy ? null : _saveDemoReport,
    ),
    const SizedBox(height: 8),
    SwTile(
      key: const ValueKey('family-unpair'),
      onTap: _busy ? null : _unpair,
      radius: c.radiusTile,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            SizedBox(width: 36, child: Icon(Icons.link_off, color: c.dangerFg)),
            const SizedBox(width: 12),
            Text(
              'Unpair',
              style: AppTypography.cardTitle.copyWith(color: c.dangerFg),
            ),
          ],
        ),
      ),
    ),
  ];
}

/// "Paired with" lead line with the indigo dot, then the paired phone's name plus "'s phone".
class _PairedHeader extends StatelessWidget {
  final String name;
  const _PairedHeader({required this.name});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.familyDot,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Paired with',
                style: AppTypography.lead.copyWith(color: c.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            "$name's phone",
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.h1.copyWith(color: c.text),
          ),
        ],
      ),
    );
  }
}

/// The paired person's card: ringed initial, name, counts, last alert.
class _PairCard extends StatelessWidget {
  final LocalPair pair;
  final List<InboxEntry> inbox;
  final VoidCallback onRename;
  const _PairCard({
    required this.pair,
    required this.inbox,
    required this.onRename,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final tests = <String>{
      for (final e in inbox)
        for (final i in e.items) i.test.toLowerCase(),
    };
    final unread = inbox.where((e) => !e.isRead).length;
    String two(int n) => n.toString().padLeft(2, '0');
    final newest = inbox.toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    final last = newest.isEmpty ? null : newest.first.relativeDate;
    return SwCard(
      key: const ValueKey('family-paired'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SwAvatar(name: pair.displayName, family: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pair.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.h3.copyWith(color: c.text),
                    ),
                    const SizedBox(height: 6),
                    const _IndigoPill('Paired phone'),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRename,
                tooltip: 'Rename',
                icon: Icon(Icons.edit_outlined, size: 20, color: c.familyFg),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SwStatCard(
                  value: two(inbox.length),
                  label: 'Alerts',
                  icon: Icons.notifications_none_rounded,
                  tint: IconChipTone.sky,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SwStatCard(
                  value: two(unread),
                  label: 'Unread',
                  icon: Icons.mark_email_unread_outlined,
                  tint: IconChipTone.pink,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SwStatCard(
                  value: two(tests.length),
                  label: 'Tests flagged',
                  icon: Icons.science_outlined,
                  tint: IconChipTone.violet,
                ),
              ),
            ],
          ),
          if (last != null) ...[
            const SizedBox(height: 16),
            const SwFadeDivider(),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: c.neutralBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'LAST ALERT :',
                        style: AppTypography.eyebrow.copyWith(
                          color: c.neutralFg,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        last,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _IndigoPill extends StatelessWidget {
  final String label;
  final bool muted;
  const _IndigoPill(this.label, {this.muted = false});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      decoration: BoxDecoration(
        color: muted ? c.neutralBg : c.familyBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: muted ? c.neutralFg : c.familyFg,
        ),
      ),
    );
  }
}

/// The alerts in one card, one row per flagged test (or one row for the
/// report when no test was named). Never a value, a lab or an exact date.
class _AlertList extends StatelessWidget {
  final List<InboxEntry> entries;
  const _AlertList({required this.entries});

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final rows = <Widget>[];
    for (final e in entries) {
      final sub = '${_cap(e.reportLabel)} · ${e.relativeDate}';
      final items = e.items;
      for (var n = 0; n < (items.isEmpty ? 1 : items.length); n++) {
        final title = items.isEmpty
            ? 'New report'
            : '${_cap(AlertService.testPhrase(items[n].test))} · '
                  '${items[n].direction.name} range';
        if (rows.isNotEmpty) {
          rows.add(Divider(height: 1, thickness: 1, color: c.lineSoft));
        }
        rows.add(_AlertRow(title: title, sub: sub, unread: !e.isRead));
      }
    }
    return SwCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(children: rows),
    );
  }
}

class _AlertRow extends StatelessWidget {
  final String title;
  final String sub;
  final bool unread;
  const _AlertRow({
    required this.title,
    required this.sub,
    required this.unread,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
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
                  style: AppTypography.cardTitle.copyWith(color: c.text),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: AppTypography.cardSub.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          unread
              ? const KeyedSubtree(
                  key: ValueKey('family-unread-dot'),
                  child: _IndigoPill('New'),
                )
              : const _IndigoPill('Seen', muted: true),
        ],
      ),
    );
  }
}
