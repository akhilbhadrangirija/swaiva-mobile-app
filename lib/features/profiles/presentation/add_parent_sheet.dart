import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import 'active_profile_provider.dart';

/// Creates profile 2 (one parent) and switches to it.
class AddParentSheet extends ConsumerStatefulWidget {
  const AddParentSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.deep,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const AddParentSheet(),
    );
  }

  @override
  ConsumerState<AddParentSheet> createState() => _AddParentSheetState();
}

class _AddParentSheetState extends ConsumerState<AddParentSheet> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name, e.g. Amma or Dad');
      return;
    }
    try {
      final parent = ref.read(profilesProvider.notifier).addParent(name);
      ref.read(activeProfileIdProvider.notifier).select(parent.id);
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = 'Could not add the parent profile');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Add a parent',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.bright,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Their reports get their own timeline, kept apart from yours. '
            'Everything stays on this phone.',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 13,
              color: AppColors.softText,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('parent-name-field'),
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            style: const TextStyle(color: AppColors.bright),
            decoration: InputDecoration(
              labelText: 'What do you call them?',
              hintText: 'Amma',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const ValueKey('add-parent-submit'),
            onPressed: _submit,
            child: const Text('Add parent'),
          ),
        ],
      ),
    );
  }
}
