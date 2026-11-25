import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../shared/widgets/sw_components.dart';
import '../data/consent_repository.dart';
import '../domain/purpose_copy.dart';
import 'consent_providers.dart';

/// One-screen notice shown before the first cloud call for a purpose.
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
    final agreed = await showSwSheet<bool>(
      context,
      useRootNavigator: true,
      dismissible: false,
      (_) =>
          ConsentNoticeSheet(profileId: profileId, purpose: purpose),
    );
    return agreed ?? false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sw;
    final copy = PurposeCopy.of(purpose);
    final bodyStyle = TextStyle(fontSize: 13, height: 1.45, color: c.text);

    return SwSheet(
      children: [
        const Eyebrow('Before anything leaves this phone'),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          child: Text(
            copy.title,
            style: AppTypography.sheetTitle.copyWith(color: c.title),
          ),
        ),
        _Kv(label: 'Purpose', child: Text(copy.whatFor, style: bodyStyle)),
        _Kv(
          label: 'Sent',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final d in copy.dataSent)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text('• $d', style: bodyStyle),
                ),
            ],
          ),
        ),
        _Kv(
          label: 'Never sent',
          child: Text(
            copy.notSent.join(', '),
            style: bodyStyle.copyWith(color: c.dangerFg),
          ),
        ),
        _Kv(label: 'Sent to', child: Text(copy.receiver, style: bodyStyle)),
        if (purpose.isGemini)
          _Kv(
            label: 'Kept here',
            child: Text(
              'Every call is written to the send log on this phone: what '
              'for, how many facts, how many characters.',
              style: bodyStyle,
            ),
          ),
        _Kv(
          label: 'Turn off',
          last: true,
          child: Text(copy.turnOff, style: bodyStyle),
        ),
        const SizedBox(height: 12),
        SwButton(
          'I agree',
          key: const ValueKey('consent-agree'),
          onPressed: () {
            ref.read(consentRepositoryProvider).grant(profileId, purpose);
            Navigator.of(context).pop(true);
          },
        ),
        const SizedBox(height: 8),
        SwButton.ghost(
          'Not now, keep it on this phone',
          key: const ValueKey('consent-decline'),
          onPressed: () {
            ref.read(consentRepositoryProvider).revoke(profileId, purpose);
            Navigator.of(context).pop(false);
          },
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'NOTICE ${ConsentRepository.noticeVersion} · '
            '${purpose.value.toUpperCase()}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 11,
              color: c.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

/// `.kv`: a 96px mono label column and the value, hairline below.
class _Kv extends StatelessWidget {
  final String label;
  final Widget child;
  final bool last;
  const _Kv({required this.label, required this.child, this.last = false});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.lineSoft)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, right: 10),
              child: Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11,
                  height: 1.6,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.76,
                  color: c.textMuted,
                ),
              ),
            ),
          ),
          Expanded(child: child),
        ],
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
