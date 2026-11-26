import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../shared/widgets/sw_cards.dart';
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
      (_) => ConsentNoticeSheet(profileId: profileId, purpose: purpose),
    );
    return agreed ?? false;
  }

  void _showFull(BuildContext context, PurposeCopy copy) {
    showSwInfo(
      context,
      title: 'Full notice',
      points: [
        SwInfoPoint(icon: Icons.flag_outlined, text: copy.whatFor),
        SwInfoPoint(
          icon: Icons.upload_outlined,
          text: 'Sent: ${copy.dataSent.join(' ')}',
        ),
        SwInfoPoint(
          icon: Icons.block_outlined,
          text: 'Never sent: ${copy.notSent.join(', ')}.',
        ),
        SwInfoPoint(icon: Icons.cloud_outlined, text: copy.receiver),
        if (purpose.isGemini)
          const SwInfoPoint(
            icon: Icons.receipt_long_outlined,
            text:
                'Every call is written to the send log on this phone: what '
                'for, how many facts, how many characters.',
          ),
        SwInfoPoint(icon: Icons.toggle_off_outlined, text: copy.turnOff),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sw;
    final copy = PurposeCopy.of(purpose);
    final lineStyle = AppTypography.bodyMedium.copyWith(color: c.text);

    return SwSheet(
      children: [
        Row(
          children: [
            const Expanded(child: Eyebrow('Before anything leaves this phone')),
            SwInfoButton(
              tooltip: 'Full notice',
              onTap: () => _showFull(context, copy),
            ),
          ],
        ),
        Text(
          copy.title,
          style: AppTypography.sheetTitle.copyWith(color: c.title),
        ),
        const SizedBox(height: 14),
        SwTile(
          outlined: true,
          radius: c.radiusTile,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _NoticeRow(
                label: 'Purpose',
                child: Text(copy.whatFor, style: lineStyle),
              ),
              const SwFadeDivider(),
              _NoticeRow(
                label: 'Sent',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final d in copy.dataSentShort)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text('• $d', style: lineStyle),
                      ),
                  ],
                ),
              ),
              const SwFadeDivider(),
              _NoticeRow(
                label: 'Never sent',
                danger: true,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final n in copy.notSent)
                      SwStatusChip(n, icon: Icons.close, tone: SwTone.high),
                  ],
                ),
              ),
              const SwFadeDivider(),
              _NoticeRow(
                label: 'Sent to',
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SwStatusChip(
                    'To ${copy.receiverShort}',
                    icon: Icons.cloud_outlined,
                    tone: SwTone.info,
                  ),
                ),
              ),
              const SwFadeDivider(),
              _NoticeRow(
                label: 'Turn off',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(copy.turnOffShort, style: lineStyle),
                    if (purpose.isGemini)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Each call is logged on this phone',
                          style: lineStyle.copyWith(color: c.textSoft),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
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
          'Not now — keep it on this phone',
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

/// One labelled row of the notice: a small caps label over the content.
class _NoticeRow extends StatelessWidget {
  final String label;
  final Widget child;
  final bool danger;
  const _NoticeRow({
    required this.label,
    required this.child,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(label, color: danger ? c.highFg : null),
          const SizedBox(height: 6),
          child,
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
  return ConsentNoticeSheet.show(
    context,
    profileId: profileId,
    purpose: purpose,
  );
}
