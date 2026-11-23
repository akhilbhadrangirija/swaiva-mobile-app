import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('CLOUD AI · ${name.toUpperCase()}', style: AppTypography.eyebrow),
        const SizedBox(height: 6),
        // Material (not a decorated Container) so the switch tiles' ink
        // shows on this surface.
        Material(
          color: AppColors.soft,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StatusLine(availability: availability, config: config),
                if (kFictionalDataOnly)
                  const Padding(
                    padding: EdgeInsets.only(top: 6, right: 8),
                    child: Text(
                      'Test build: use fictional reports only until the AI '
                      'provider terms are confirmed.',
                      key: ValueKey('fictional-data-banner'),
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12,
                        color: AppColors.review,
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                for (final purpose in ConsentPurpose.values)
                  SwitchListTile(
                    key: ValueKey('consent-switch-${purpose.value}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      PurposeCopy.of(purpose).switchLabel,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 14,
                        color: AppColors.bright,
                      ),
                    ),
                    subtitle: Text(
                      PurposeCopy.of(purpose).whatFor,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12,
                        color: AppColors.softText,
                      ),
                    ),
                    value: repo.isGranted(profileId, purpose),
                    onChanged: (on) async {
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
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'SEND LOG · ${log.length} ${log.length == 1 ? 'CALL' : 'CALLS'}',
          style: AppTypography.eyebrow,
        ),
        const SizedBox(height: 6),
        Container(
          key: const ValueKey('send-log'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.soft,
            borderRadius: BorderRadius.circular(24),
          ),
          child: log.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'No cloud calls yet. Nothing has left this phone.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 13,
                      color: AppColors.softText,
                    ),
                  ),
                )
              : Column(children: [for (final e in log) _SendLogRow(entry: e)]),
        ),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  final FirebaseBootstrapResult availability;
  final CloudConfig config;
  const _StatusLine({required this.availability, required this.config});

  @override
  Widget build(BuildContext context) {
    final (text, color) = !availability.isReady
        ? (
            'Cloud AI is not set up in this build. Nothing can be sent.',
            AppColors.muted,
          )
        : !config.cloudEnabled
        ? ('Cloud AI is paused for everyone right now.', AppColors.muted)
        : (
            'Sent only for switches that are on, to ${PurposeCopy.provider}.',
            AppColors.softText,
          );
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Text(
        text,
        key: const ValueKey('cloud-status'),
        style: TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 12,
          color: color,
        ),
      ),
    );
  }
}

class _SendLogRow extends StatelessWidget {
  final SendLogEntry entry;
  const _SendLogRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final when = DateFormat('d MMM, h:mm a')
        .format(DateTime.fromMillisecondsSinceEpoch(entry.sentAt));
    final facts = entry.factCount == 0
        ? 'report text'
        : '${entry.factCount} ${entry.factCount == 1 ? 'fact' : 'facts'}';
    return Padding(
      key: ValueKey('send-log-row-${entry.id}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.cloud_upload_outlined,
            size: 18,
            color: AppColors.blue,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  PurposeCopy.of(entry.purpose).switchLabel,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.bright,
                  ),
                ),
                Text(
                  '$facts · ${entry.charsSent} characters · ${entry.model}',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 11,
                    color: AppColors.softText,
                  ),
                ),
              ],
            ),
          ),
          Text(
            when,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 11,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
