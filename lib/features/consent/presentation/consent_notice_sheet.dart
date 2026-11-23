import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/profile_entry.dart';
import '../../vault/presentation/vault_providers.dart';
import '../domain/purpose_copy.dart';
import 'consent_providers.dart';

/// One-screen notice shown before the first cloud call for a purpose.
///
/// For the parent's profile it asks to hand the phone over, and the parent
/// taps "I agree" themselves; that tap is what records the parent's consent.
class ConsentNoticeSheet extends ConsumerWidget {
  final int profileId;
  final ConsentPurpose purpose;

  const ConsentNoticeSheet({
    super.key,
    required this.profileId,
    required this.purpose,
  });

  /// Shows the notice. Returns true only if "I agree" was tapped. "Not now"
  /// records a decline, so the notice is not shown again on every call.
  static Future<bool> show(
    BuildContext context, {
    required int profileId,
    required ConsentPurpose purpose,
  }) async {
    final agreed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      backgroundColor: AppColors.deep,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          ConsentNoticeSheet(profileId: profileId, purpose: purpose),
    );
    return agreed ?? false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = PurposeCopy.of(purpose);
    final profile = ref.watch(databaseProvider).getProfile(profileId);
    final isParent = profile?.relation == ProfileRelation.parent;
    final name = profile?.displayName ?? '';

    Widget heading(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text(t.toUpperCase(), style: AppTypography.eyebrow),
    );
    Widget body(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        t,
        style: const TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 14,
          height: 1.4,
          color: AppColors.bright,
        ),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isParent)
              Container(
                key: const ValueKey('parent-handover'),
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Please hand the phone to $name. This is about their '
                  'records, so $name needs to read this and decide.',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.bright,
                  ),
                ),
              ),
            Text(
              copy.title,
              style: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.bright,
              ),
            ),
            heading('Why'),
            body(copy.whatFor),
            heading('What is sent'),
            for (final d in copy.dataSent) body('• $d'),
            heading('Never sent'),
            body(PurposeCopy.neverSent.join(', ')),
            heading('Who receives it'),
            body(PurposeCopy.provider),
            heading('How to turn it off'),
            body(PurposeCopy.howToTurnOff),
            const SizedBox(height: 18),
            FilledButton(
              key: const ValueKey('consent-agree'),
              onPressed: () {
                ref
                    .read(consentRepositoryProvider)
                    .grant(profileId, purpose, agreedBySubject: true);
                Navigator.of(context).pop(true);
              },
              child: Text(isParent ? '$name: I agree' : 'I agree'),
            ),
            const SizedBox(height: 6),
            TextButton(
              key: const ValueKey('consent-decline'),
              onPressed: () {
                ref.read(consentRepositoryProvider).revoke(profileId, purpose);
                Navigator.of(context).pop(false);
              },
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Use before any cloud call: true if consent is (or just became) granted.
/// Shows the notice only if the purpose was never answered for this profile.
Future<bool> ensureCloudConsent(
  BuildContext context,
  WidgetRef ref, {
  required int profileId,
  required ConsentPurpose purpose,
}) async {
  final repo = ref.read(consentRepositoryProvider);
  if (repo.isGranted(profileId, purpose)) return true;
  if (repo.hasDecided(profileId, purpose)) return false;
  if (!context.mounted) return false;
  return ConsentNoticeSheet.show(context, profileId: profileId, purpose: purpose);
}
