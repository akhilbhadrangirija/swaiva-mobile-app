import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/profile_entry.dart';
import '../../../core/firebase/firebase_providers.dart';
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
      _say('This phone is already paired. Unpair first.');
    } on FamilyUnavailable {
      _say('Pairing needs an internet connection. Try again.');
    } on InviteInvalid {
      _say(FamilyScreen.invalidCode);
    } catch (_) {
      _say('Something went wrong. Try again.');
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
              'Only saved on this phone. Never sent to Firebase.',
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
          'Both phones forget the pair and no new alerts are sent. Alerts '
          'already in your inbox stay on this phone.',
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
      _say('No longer paired');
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
    if (outcome == null) return 'Report saved. The alert could not be sent.';
    if (outcome.sent) return 'Report saved. Alert sent to $name.';
    return switch (outcome.skipped!) {
      AlertSkip.sharingOff =>
        'Report saved. "Share alerts" is off, so no alert was sent.',
      AlertSkip.notPaired => 'Report saved. Not paired, so no alert was sent.',
      AlertSkip.nothingOutOfRange =>
        'Report saved. Nothing is outside its printed range.',
      AlertSkip.featureOff =>
        'Report saved. Alerts are switched off for this build.',
      AlertSkip.noAccount =>
        'Report saved. No connection, so the alert was not sent.',
    };
  }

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
            const ScreenBar(title: 'Family'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(6, 8, 6, 18),
                    child: SubviewHeader(
                      eyebrow: 'Pairing',
                      title: 'Family alerts',
                      lede: PurposeCopy.alertsLine,
                    ),
                  ),
                  if (!ready || !config.pairingEnabled)
                    SwTile(
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const IconChip(Icons.cloud_off_outlined),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              !ready
                                  ? 'Family pairing needs Firebase, which is '
                                        'not set up in this build.'
                                  : 'Family pairing is switched off for this '
                                        'build.',
                              key: const ValueKey('family-unavailable'),
                              style: _body(c),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (pair == null)
                    ..._pairChoices(c)
                  else
                    ..._pairedSection(c, pair, sharing, config.alertsEnabled),
                  const GroupTitle('Inbox'),
                  if (inbox.isEmpty)
                    const EmptyState(
                      title: 'No alerts yet',
                      body: 'Alerts from your family member appear here.',
                    )
                  else
                    SettingsGroup(
                      children: [
                        for (final e in inbox) _InboxRow(entry: e, peer: pair),
                      ],
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
                    child: Text(
                      FamilyScreen.notEmergency,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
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

  /// Not paired yet: the explanation, then the two ways to pair (`.opt`).
  List<Widget> _pairChoices(SwaivaColors c) => [
    SwTile(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pair with one family member',
            style: AppTypography.cardTitle.copyWith(
              fontSize: 15,
              color: c.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'One of you shows a code, the other scans it. The code works '
            'once and expires after 10 minutes.',
            style: _body(c),
          ),
        ],
      ),
    ),
    const SizedBox(height: 2),
    SwOption(
      key: const ValueKey('family-invite'),
      icon: Icons.qr_code_2,
      title: 'Show my code',
      onTap: _busy ? null : _invite,
      trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
    ),
    SwOption(
      key: const ValueKey('family-scan'),
      icon: Icons.qr_code_scanner,
      tone: IconChipTone.violet,
      title: 'Scan a code',
      onTap: _busy ? null : _scan,
      trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
    ),
  ];

  /// Paired: who, the "Share alerts" switch, the demo report and Unpair.
  List<Widget> _pairedSection(
    SwaivaColors c,
    LocalPair pair,
    bool sharing,
    bool alertsEnabled,
  ) => [
    SettingsGroup(
      children: [
        SettingRow(
          key: const ValueKey('family-paired'),
          icon: Icons.link,
          title: 'Paired with ${pair.displayName}',
          trailing: TextButton(
            onPressed: _askName,
            style: TextButton.styleFrom(
              foregroundColor: c.link,
              minimumSize: const Size(44, 44),
            ),
            child: const Text('Rename'),
          ),
        ),
        SettingRow(
          icon: Icons.notifications_outlined,
          title: 'Share alerts',
          subtitle: alertsEnabled
              ? 'When you save a report with a result outside its printed '
                    'range, ${pair.displayName} gets an alert.'
              : 'Alerts are switched off for this build.',
          trailing: SwToggle(
            key: const ValueKey('share-alerts-switch'),
            value: sharing,
            semanticLabel: 'Share alerts',
            onChanged: alertsEnabled && !_busy ? _setSharing : null,
          ),
        ),
      ],
    ),
    const SizedBox(height: 10),
    SwButton.ghost(
      'Save the demo report (110 mg/dL)',
      key: const ValueKey('family-demo-report'),
      icon: Icons.science_outlined,
      onPressed: _busy ? null : _saveDemoReport,
    ),
    const SizedBox(height: 10),
    SettingsGroup(
      children: [
        SettingRow(
          key: const ValueKey('family-unpair'),
          icon: Icons.link_off,
          title: 'Unpair',
          danger: true,
          onTap: _busy ? null : _unpair,
        ),
      ],
    ),
  ];
}

TextStyle _body(SwaivaColors c) =>
    TextStyle(fontSize: 13, height: 1.5, color: c.textSoft);

/// `.logrow`: icon chip, the alert lines, where it came from, and the time.
/// Unread alerts get a dot.
class _InboxRow extends StatelessWidget {
  final InboxEntry entry;
  final LocalPair? peer;
  const _InboxRow({required this.entry, required this.peer});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final name = peer?.displayName ?? 'Your family member';
    final lines = entry.items.length == 1
        ? [AlertService.headline(name, entry.items.single)]
        : [
            "$name's new report:",
            for (final i in entry.items)
              '• ${AlertService.testPhrase(i.test)} ${i.direction.name} the '
                  "lab's printed range",
          ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconChip(
            Icons.notifications_active_outlined,
            tone: IconChipTone.violet,
            size: 32,
            iconSize: 16,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final l in lines)
                  Text(
                    l,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                const SizedBox(height: 3),
                Text(
                  'From a ${entry.reportLabel}',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                entry.relativeDate,
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11,
                  color: c.textMuted,
                ),
              ),
              if (!entry.isRead) ...[
                const SizedBox(height: 6),
                Container(
                  key: const ValueKey('family-unread-dot'),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.highFg,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
