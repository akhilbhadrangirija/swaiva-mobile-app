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
            const IconChip(Icons.shield_outlined, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Eyebrow('Before anything leaves this phone'),
                  const SizedBox(height: 4),
                  Text(
                    copy.title,
                    style: AppTypography.sheetTitle.copyWith(color: c.title),
                  ),
                ],
              ),
            ),
            SwInfoButton(
              tooltip: 'Full notice',
              onTap: () => _showFull(context, copy),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _NoticeCard(
          icon: Icons.upload_outlined,
          heading: 'Sent',
          trailing: SwStatusChip(
            'To ${copy.receiverShort}',
            icon: Icons.cloud_outlined,
            tone: SwTone.info,
          ),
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
        const SizedBox(height: 8),
        _NoticeCard(
          icon: Icons.block_outlined,
          heading: 'Never sent',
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
        const SizedBox(height: 8),
        _NoticeCard(
          icon: Icons.toggle_on_outlined,
          heading: 'Stop any time',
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
          'Not now · keep on phone',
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

/// One notice card: icon chip, heading, optional trailing chip, then content.
class _NoticeCard extends StatelessWidget {
  final IconData icon;
  final String heading;
  final Widget child;
  final Widget? trailing;
  final bool danger;
  const _NoticeCard({
    required this.icon,
    required this.heading,
    required this.child,
    this.trailing,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return SwTile(
      color: danger ? c.highBg : null,
      radius: c.radiusTile,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconChip(icon, size: 28, iconSize: 14),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  heading,
                  style: AppTypography.cardTitle.copyWith(
                    color: danger ? c.highFg : c.title,
                  ),
                ),
              ),
              if (trailing != null) Flexible(child: trailing!),
            ],
          ),
          const SizedBox(height: 8),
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
