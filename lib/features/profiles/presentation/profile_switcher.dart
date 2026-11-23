import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/database/models/profile_entry.dart';
import 'active_profile_provider.dart';
import 'add_parent_sheet.dart';

/// Home header control: whose timeline is shown. One chip per profile, plus
/// "Add a parent" while there is no parent profile yet.
class ProfileSwitcher extends ConsumerWidget {
  const ProfileSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider);
    final activeId = ref.watch(activeProfileIdProvider);
    final hasParent = profiles.any((p) => p.isParent);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final p in profiles)
            _ProfileChip(
              key: ValueKey('profile-chip-${p.id}'),
              label: _label(p),
              icon: p.isParent ? Icons.elderly_outlined : Icons.person_outline,
              selected: p.id == activeId,
              onTap: () =>
                  ref.read(activeProfileIdProvider.notifier).select(p.id),
            ),
          if (!hasParent)
            _ProfileChip(
              key: const ValueKey('add-parent-chip'),
              label: 'Add a parent',
              icon: Icons.add,
              selected: false,
              dashed: true,
              onTap: () => AddParentSheet.show(context),
            ),
        ],
      ),
    );
  }

  static String _label(ProfileEntry p) {
    if (p.isParent) return p.displayName;
    return p.displayName == 'You' ? 'You' : '${p.displayName} (you)';
  }
}

class _ProfileChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool dashed;
  final VoidCallback onTap;

  const _ProfileChip({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.dashed = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.ink : AppColors.bright;
    return Semantics(
      button: true,
      selected: selected,
      label: dashed ? label : 'Show $label\'s records',
      child: Material(
        color: selected ? AppColors.blue : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.blue : AppColors.borderCard,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: dashed ? AppColors.electric : fg),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: dashed ? AppColors.electric : fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
