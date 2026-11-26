import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/cloud/cloud_config.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/send_log_entry.dart';
import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../consent/domain/purpose_copy.dart';
import '../../consent/presentation/consent_notice_sheet.dart';
import '../../consent/presentation/consent_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';

/// Until the Gemini data-use terms for the chosen tier are confirmed, the
/// app is for fictional data only (open point O2).
const bool kFictionalDataOnly = true;

/// Privacy Center: one switch per purpose for the active profile, and the
/// log of every cloud call that was made.
class CloudPrivacySection extends ConsumerWidget {
  const CloudPrivacySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rebuild on any consent change.
    ref.watch(consentChangesProvider);
    final profile = ref.watch(activeProfileProvider);
    final profileId = ref.watch(activeProfileIdProvider);
    final repo = ref.watch(consentRepositoryProvider);
    final db = ref.watch(databaseProvider);
    final availability = ref.watch(cloudAvailabilityProvider);
    final config = ref.watch(cloudConfigSourceProvider).current;
    final log = db.getSendLog(profileId: profileId);
    final name = profile?.displayName ?? '';

    final c = context.sw;
    final agreedFmt = DateFormat('d MMM');

    String? agreedOf(ConsentPurpose purpose, bool on) {
      if (!on) return null;
      final latest = db.getLatestConsent(
        profileId: profileId,
        purpose: purpose,
      );
      if (latest == null) return null;
      final when = agreedFmt.format(
        DateTime.fromMillisecondsSinceEpoch(latest.changedAt),
      );
      return 'Agreed $when';
    }

    Future<void> flip(ConsentPurpose purpose, bool on) async {
      if (on) {
        // Turning on always goes through the notice.
        await ConsentNoticeSheet.show(
          context,
          profileId: profileId,
          purpose: purpose,
        );
      } else {
        // Off takes effect immediately, queued calls included.
        repo.revoke(profileId, purpose);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(
          name.isEmpty ? 'Cloud permissions' : 'Cloud permissions · $name',
        ),
        if (kFictionalDataOnly)
          Container(
            key: const ValueKey('fictional-data-banner'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 0, 0, 0),
            decoration: BoxDecoration(
              color: c.warnBg,
              borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
              border: c.isLight ? null : Border.all(color: c.warnBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.science_outlined, size: 18, color: c.warnFg),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Test build · fictional reports only',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: c.warnFg,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'More info',
                  onPressed: () => showSwInfo(
                    context,
                    title: 'Fictional data only',
                    points: const [
                      SwInfoPoint(
                        icon: Icons.science_outlined,
                        text:
                            'Use fictional reports only until the AI '
                            'provider terms are confirmed.',
                      ),
                    ],
                  ),
                  icon: Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: c.warnFg,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        SwCard(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              for (final purpose in ConsentPurpose.gemini) ...[
                if (purpose != ConsentPurpose.gemini.first)
                  const SwFadeDivider(),
                Builder(
                  builder: (context) {
                    final on = repo.isGranted(profileId, purpose);
                    final copy = PurposeCopy.of(purpose);
                    final status =
                        agreedOf(purpose, on) ?? 'Off · stays on this phone';
                    return _PermissionRow(
                      title: copy.switchLabel,
                      subtitle: copy.whatFor,
                      status: status,
                      on: on,
                      switchKey: ValueKey('consent-switch-${purpose.value}'),
                      onChanged: (v) => flip(purpose, v),
                      onInfo: () => showSwInfo(
                        context,
                        title: copy.switchLabel,
                        points: [
                          SwInfoPoint(
                            icon: _purposeIcon(purpose),
                            text: copy.whatFor,
                          ),
                          const SwInfoPoint(
                            icon: Icons.shield_outlined,
                            text:
                                'Only de-identified facts, never your '
                                'reports.',
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        _StatusLine(availability: availability, config: config),
        GroupTitle(
          'Send log',
          trailing: log.isEmpty
              ? null
              : SwPillButton(
                  'View All',
                  onTap: () => GoRouter.of(context).push('/audit-history'),
                ),
        ),
        SwCard(
          key: const ValueKey('send-log'),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onTap: log.isEmpty
              ? null
              : () => showSwSheet<void>(
                  context,
                  (ctx) => SwSheet(
                    title: 'Send log',
                    children: [for (final e in log) SendLogRow(entry: e)],
                  ),
                ),
          child: log.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      const IconChip(
                        Icons.history_rounded,
                        tone: IconChipTone.neutral,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Send log',
                              style: AppTypography.cardTitle.copyWith(
                                color: c.text,
                              ),
                            ),
                            Text(
                              'Nothing sent yet',
                              style: AppTypography.cardSub.copyWith(
                                color: c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SwStatusChip('0 calls'),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final e in log.take(2)) ...[
                      if (e != log.first) const SwFadeDivider(),
                      SendLogRow(entry: e),
                    ],
                    const SwFadeDivider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'The log keeps what each call was for and how '
                              'much was sent. It never stores the text.',
                              style: AppTypography.cardSub.copyWith(
                                color: c.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SwStatusChip(
                            '${log.length} ${log.length == 1 ? 'call' : 'calls'}',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// One consent switch: title, what it is for, its status, and the toggle.
class _PermissionRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final String status;
  final bool on;
  final Key switchKey;
  final ValueChanged<bool> onChanged;
  final VoidCallback onInfo;
  const _PermissionRow({
    required this.title,
    required this.subtitle,
    required this.status,
    required this.on,
    required this.switchKey,
    required this.onChanged,
    required this.onInfo,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return InkWell(
      onTap: () => onChanged(!on),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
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
                    subtitle,
                    style: AppTypography.cardSub.copyWith(color: c.textMuted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    status,
                    style: AppTypography.cardSub.copyWith(
                      fontWeight: FontWeight.w600,
                      color: on ? c.link : c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            SwInfoButton(onTap: onInfo),
            SwToggle(
              key: switchKey,
              value: on,
              onChanged: onChanged,
              semanticLabel: title,
            ),
          ],
        ),
      ),
    );
  }
}

IconData _purposeIcon(ConsentPurpose p) => switch (p) {
  ConsentPurpose.readReport => Icons.description_outlined,
  ConsentPurpose.explain => Icons.auto_awesome_outlined,
  ConsentPurpose.visitBrief => Icons.assignment_outlined,
  _ => Icons.cloud_outlined,
};

IconChipTone _purposeTone(ConsentPurpose p) => switch (p) {
  ConsentPurpose.explain => IconChipTone.violet,
  ConsentPurpose.visitBrief => IconChipTone.green,
  _ => IconChipTone.blue,
};

class _StatusLine extends StatelessWidget {
  final FirebaseBootstrapResult availability;
  final CloudConfig config;
  const _StatusLine({required this.availability, required this.config});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final text = !availability.isReady
        ? 'Cloud AI not set up · nothing sent'
        : !config.cloudEnabled
        ? 'Cloud AI paused · nothing sent'
        : 'Only de-identified facts · each call logged · off stops at once';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
      child: Text(
        text,
        key: const ValueKey('cloud-status'),
        style: TextStyle(fontSize: 12, height: 1.45, color: c.textMuted),
      ),
    );
  }
}

/// `.logrow`: icon chip, purpose, counts, and the time in mono at the right.
class SendLogRow extends StatelessWidget {
  final SendLogEntry entry;
  const SendLogRow({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final when = DateFormat('d MMM, h:mm a')
        .format(DateTime.fromMillisecondsSinceEpoch(entry.sentAt));
    final facts = entry.factCount == 0
        ? 'report text'
        : '${entry.factCount} ${entry.factCount == 1 ? 'fact' : 'facts'}';
    return Padding(
      key: ValueKey('send-log-row-${entry.id}'),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconChip(
            _purposeIcon(entry.purpose),
            tone: _purposeTone(entry.purpose),
            size: 32,
            iconSize: 16,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  PurposeCopy.of(entry.purpose).switchLabel,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$facts · ${entry.charsSent} characters · ${entry.model}',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            when,
            style: TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 11,
              color: c.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
