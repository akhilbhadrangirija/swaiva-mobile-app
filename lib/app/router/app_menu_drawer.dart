import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/family/presentation/family_providers.dart';
import '../../features/vault/presentation/vault_providers.dart';
import '../../shared/widgets/sw_cards.dart';
import '../../shared/widgets/sw_components.dart';
import '../theme/app_typography.dart';
import '../theme/appearance.dart';
import '../theme/swaiva_colors.dart';

/// The menu drawer from the Emerald design (D-052): the owner, family,
/// privacy shortcuts, appearance, help and the safety line. Every row only
/// navigates; nothing here changes data.
class AppMenuDrawer extends ConsumerWidget {
  final VoidCallback onFamily;
  final VoidCallback onPrivacy;
  final VoidCallback onSendLog;

  const AppMenuDrawer({
    super.key,
    required this.onFamily,
    required this.onPrivacy,
    required this.onSendLog,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sw;
    final db = ref.watch(databaseProvider);
    final name = (db.getSetting('user_profile_name') ?? '').trim();
    final pair = ref.watch(familyPairProvider);
    final unread = ref
        .watch(familyInboxProvider)
        .where((e) => !e.isRead)
        .length;
    final appearance = ref.watch(appearanceProvider);
    final peer = pair?.peerName.trim() ?? '';

    void close() => Navigator.of(context).pop();

    return Drawer(
      key: const Key('app-menu'),
      width: 312,
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(
          right: Radius.circular(c.radiusSheet),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 0, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'SWAIVA',
                      style: AppTypography.wordmark.copyWith(color: c.title),
                    ),
                  ),
                  _CloseButton(onTap: close),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
              child: Row(
                children: [
                  SwAvatar(name: name.isEmpty ? 'You' : name, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'You' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.cardTitle.copyWith(
                            fontSize: 16,
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Owner · this phone',
                          style: AppTypography.cardSub.copyWith(
                            color: c.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _MenuRow(
              key: const Key('menu-family-alerts'),
              icon: Icons.notifications_none_rounded,
              title: 'Family alerts',
              subtitle: unread > 0 ? '$unread new' : null,
              onTap: () {
                close();
                onFamily();
              },
            ),
            _MenuRow(
              key: const Key('menu-pair'),
              icon: Icons.qr_code_2_rounded,
              title: 'Pair a family phone',
              subtitle: pair == null
                  ? null
                  : (peer.isEmpty ? 'Paired' : 'Paired with $peer'),
              onTap: () {
                close();
                onFamily();
              },
            ),
            _MenuRow(
              key: const Key('menu-privacy'),
              icon: Icons.shield_outlined,
              title: 'Privacy Center',
              onTap: () {
                close();
                onPrivacy();
              },
            ),
            _MenuRow(
              key: const Key('menu-send-log'),
              icon: Icons.receipt_long_outlined,
              title: 'Send log',
              onTap: () {
                close();
                onSendLog();
              },
            ),
            _MenuRow(
              key: const Key('menu-answers'),
              icon: Icons.auto_awesome_outlined,
              title: 'Answers & on-device model',
              onTap: () {
                close();
                onPrivacy();
              },
            ),
            _MenuRow(
              key: const Key('menu-appearance'),
              icon: Icons.contrast_rounded,
              title: 'Appearance',
              subtitle: appearance.label,
              onTap: () {
                close();
                onPrivacy();
              },
            ),
            _MenuRow(
              key: const Key('menu-help'),
              icon: Icons.help_outline_rounded,
              title: 'Help & safety',
              onTap: () => showSwInfo(
                context,
                title: 'Help & safety',
                points: const [
                  SwInfoPoint(
                    icon: Icons.phone_android_rounded,
                    text: 'Your records stay on this phone.',
                  ),
                  SwInfoPoint(
                    icon: Icons.fact_check_outlined,
                    text: 'Answers come from your reports, with sources.',
                  ),
                  SwInfoPoint(
                    icon: Icons.medical_services_outlined,
                    text: 'Not a diagnostic tool. Ask your doctor.',
                  ),
                  SwInfoPoint(
                    icon: Icons.emergency_outlined,
                    text: 'In an emergency, call 112.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Not a diagnostic tool. In an emergency, call 112.',
                style: AppTypography.cardSub.copyWith(
                  fontSize: 11,
                  color: c.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _MenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(c.radiusTile),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: c.textSoft),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: c.text,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      style: AppTypography.cardSub.copyWith(color: c.textMuted),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Tooltip(
      message: 'Close menu',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Material(
            color: c.surface,
            shape: CircleBorder(side: BorderSide(color: c.line)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(Icons.close_rounded, size: 20, color: c.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
