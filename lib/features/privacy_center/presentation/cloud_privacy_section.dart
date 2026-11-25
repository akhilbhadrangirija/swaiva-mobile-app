import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

    String subtitleOf(ConsentPurpose purpose, bool on) {
      final whatFor = PurposeCopy.of(purpose).whatFor;
      if (!on) return whatFor;
      final latest = db.getLatestConsent(
        profileId: profileId,
        purpose: purpose,
      );
      if (latest == null) return whatFor;
      final when = agreedFmt.format(
        DateTime.fromMillisecondsSinceEpoch(latest.changedAt),
      );
      return '$whatFor\nAgreed $when · notice ${latest.noticeVersion}';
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: c.warnBg,
              borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
              border: c.isLight ? null : Border.all(color: c.warnBorder),
            ),
            child: Text(
              'Test build: use fictional reports only until the AI '
              'provider terms are confirmed.',
              style: TextStyle(fontSize: 12, height: 1.4, color: c.warnFg),
            ),
          ),
        SettingsGroup(
          children: [
            for (final purpose in ConsentPurpose.gemini)
              Builder(
                builder: (context) {
                  final on = repo.isGranted(profileId, purpose);
                  return SettingRow(
                    icon: _purposeIcon(purpose),
                    title: PurposeCopy.of(purpose).switchLabel,
                    subtitle: subtitleOf(purpose, on),
                    onTap: () => flip(purpose, !on),
                    trailing: SwToggle(
                      key: ValueKey('consent-switch-${purpose.value}'),
                      value: on,
                      semanticLabel: PurposeCopy.of(purpose).switchLabel,
                      onChanged: (v) => flip(purpose, v),
                    ),
                  );
                },
              ),
          ],
        ),
        _StatusLine(availability: availability, config: config),
        GroupTitle(
          'Send log · ${log.length} ${log.length == 1 ? 'call' : 'calls'}',
        ),
        KeyedSubtree(
          key: const ValueKey('send-log'),
          child: SettingsGroup(
            children: log.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        'No cloud calls yet. Nothing has left this phone.',
                        style: AppTypography.cardSub.copyWith(
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ]
                : [for (final e in log) _SendLogRow(entry: e)],
          ),
        ),
      ],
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
        ? 'Cloud AI is not set up in this build. Nothing can be sent.'
        : !config.cloudEnabled
        ? 'Cloud AI is paused for everyone right now.'
        : 'Sent only for switches that are on, to ${PurposeCopy.provider}. '
              'Turning a switch off stops calls at once.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Text(
        text,
        key: const ValueKey('cloud-status'),
        style: TextStyle(fontSize: 12, height: 1.45, color: c.textMuted),
      ),
    );
  }
}

/// `.logrow`: icon chip, purpose, counts, and the time in mono at the right.
class _SendLogRow extends StatelessWidget {
  final SendLogEntry entry;
  const _SendLogRow({required this.entry});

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
      padding: const EdgeInsets.symmetric(vertical: 12),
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
