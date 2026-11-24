import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/profile_entry.dart';
import '../../../core/firebase/firebase_providers.dart';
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
            const Text(
              'Only saved on this phone. Never sent to Firebase.',
              style: TextStyle(fontSize: 12),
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
          banner:
              'Fictional demo report. Check the rows, then save. Saving '
              'sends a family alert if "Share alerts" is on.',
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
    final ready = ref.watch(cloudAvailabilityProvider).isReady;
    final config = ref.watch(cloudConfigSourceProvider).current;
    final pair = ref.watch(familyPairProvider);
    final inbox = ref.watch(familyInboxProvider);
    final sharing = ref
        .watch(consentRepositoryProvider)
        .isGranted(ProfileIds.self, ConsentPurpose.shareAlerts);

    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.bright,
        title: const Text('Family'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _Note(PurposeCopy.alertsLine),
          const SizedBox(height: 12),
          if (!ready || !config.pairingEnabled)
            _Card(
              child: Text(
                !ready
                    ? 'Family pairing needs Firebase, which is not set up in '
                          'this build.'
                    : 'Family pairing is switched off for this build.',
                key: const ValueKey('family-unavailable'),
                style: _body,
              ),
            )
          else if (pair == null)
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Pair with one family member', style: _title),
                  const SizedBox(height: 6),
                  const Text(
                    'One of you shows a code, the other scans it. The code '
                    'works once and expires after 10 minutes.',
                    style: _body,
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const ValueKey('family-invite'),
                    onPressed: _busy ? null : _invite,
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Show my code'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('family-scan'),
                    onPressed: _busy ? null : _scan,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Scan a code'),
                  ),
                ],
              ),
            )
          else
            _pairedCard(pair, sharing, config.alertsEnabled),
          const SizedBox(height: 16),
          const Text('INBOX', style: AppTypography.eyebrow),
          const SizedBox(height: 6),
          if (inbox.isEmpty)
            const _Card(
              child: Text(
                'Alerts from your family member appear here.',
                style: _body,
              ),
            )
          else
            for (final e in inbox) _InboxCard(entry: e, peer: pair),
          const SizedBox(height: 16),
          const _Note(FamilyScreen.notEmergency),
        ],
      ),
    );
  }

  Widget _pairedCard(LocalPair pair, bool sharing, bool alertsEnabled) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.link, color: AppColors.ok),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Paired with ${pair.displayName}',
                  key: const ValueKey('family-paired'),
                  style: _title,
                ),
              ),
              TextButton(onPressed: _askName, child: const Text('Rename')),
            ],
          ),
          const Divider(height: 24),
          SwitchListTile(
            key: const ValueKey('share-alerts-switch'),
            contentPadding: EdgeInsets.zero,
            value: sharing,
            onChanged: alertsEnabled && !_busy ? _setSharing : null,
            title: const Text('Share alerts', style: _title),
            subtitle: Text(
              alertsEnabled
                  ? 'When you save a report with a result outside its printed '
                        'range, ${pair.displayName} gets an alert.'
                  : 'Alerts are switched off for this build.',
              style: _body,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('family-demo-report'),
            onPressed: _busy ? null : _saveDemoReport,
            icon: const Icon(Icons.science_outlined),
            label: const Text('Save the demo report (110 mg/dL)'),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const ValueKey('family-unpair'),
            onPressed: _busy ? null : _unpair,
            child: const Text('Unpair'),
          ),
        ],
      ),
    );
  }
}

const TextStyle _title = TextStyle(
  fontFamily: AppTypography.fontSans,
  fontSize: 16,
  fontWeight: FontWeight.w700,
  color: AppColors.bright,
);

const TextStyle _body = TextStyle(
  fontFamily: AppTypography.fontSans,
  fontSize: 14,
  height: 1.4,
  color: AppColors.softText,
);

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: AppColors.deep,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.borderCard),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontFamily: AppTypography.fontSans,
      fontSize: 13,
      color: AppColors.muted,
    ),
  );
}

class _InboxCard extends StatelessWidget {
  final InboxEntry entry;
  final LocalPair? peer;
  const _InboxCard({required this.entry, required this.peer});

  @override
  Widget build(BuildContext context) {
    final name = peer?.displayName ?? 'Your family member';
    final lines = entry.items.length == 1
        ? [AlertService.headline(name, entry.items.single)]
        : [
            "$name's new report:",
            for (final i in entry.items)
              '• ${AlertService.testPhrase(i.test)} ${i.direction.name} the '
                  "lab's printed range",
          ];
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines) Text(l, style: _title.copyWith(fontSize: 15)),
          const SizedBox(height: 6),
          Text(
            'From a ${entry.reportLabel} · ${entry.relativeDate}',
            style: _body.copyWith(fontSize: 12),
          ),
        ],
      ),
    );
  }
}
