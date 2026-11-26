import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/swaiva_colors.dart';
import '../../../core/ai/writer/writer_preference.dart';
import '../../../core/ai/writer/writer_providers.dart';
import '../../../core/ai/writer/writer_selector.dart';
import '../../../core/database/models/consent_record.dart';
import '../../consent/presentation/consent_notice_sheet.dart';
import '../../consent/presentation/consent_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';

/// Privacy Center: who writes Ask answers. Choosing Google AI goes through
/// the `explain` consent notice first.
class AnswerWriterSection extends ConsumerWidget {
  const AnswerWriterSection({super.key});

  static const _copy = {
    WriterPreference.auto: (
      'Automatic',
      'Gemma on the phone when available, else Gemini with consent',
    ),
    WriterPreference.onDevice: (
      'On this phone (Gemma)',
      'Nothing is sent · needs the 2.58 GB model',
    ),
    WriterPreference.cloud: (
      'Google AI (Gemini)',
      'Only when Explain results is on · facts only, never reports',
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(consentChangesProvider);
    final choice = ref.watch(writerPreferenceProvider);
    final profileId = ref.watch(activeProfileIdProvider);
    final explainOn = ref
        .watch(consentRepositoryProvider)
        .isGranted(profileId, ConsentPurpose.explain);

    Future<void> choose(WriterPreference? next) async {
      if (next == null || next == choice) return;
      if (next == WriterPreference.cloud && !explainOn) {
        final agreed = await ConsentNoticeSheet.show(
          context,
          profileId: profileId,
          purpose: ConsentPurpose.explain,
        );
        if (!agreed) return;
      }
      ref.read(writerPreferenceProvider.notifier).set(next);
    }

    final c = context.sw;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupTitle('Answers written by'),
        RadioGroup<WriterPreference>(
          groupValue: choice,
          onChanged: choose,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final p in WriterPreference.values)
                SwOption(
                  key: ValueKey('answer-writer-${p.value}'),
                  icon: _icons[p]!.$1,
                  tone: _icons[p]!.$2,
                  title: _copy[p]!.$1,
                  subtitle: _copy[p]!.$2,
                  selected: p == choice,
                  onTap: () => choose(p),
                  trailing: Radio<WriterPreference>(
                    value: p,
                    fillColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? c.primary
                          : c.textMuted,
                    ),
                  ),
                ),
              if (choice == WriterPreference.cloud && !explainOn)
                const _Note(
                  key: ValueKey('answer-writer-consent-off'),
                  text: 'Consent off · Gemma writes',
                  icon: Icons.info_outline_rounded,
                ),
              if (kAiPathOverride != 'auto')
                const _Note(
                  text: 'Test build: $kAiPathOverride only',
                  icon: Icons.science_outlined,
                ),
            ],
          ),
        ),
      ],
    );
  }

  static const _icons = {
    WriterPreference.auto: (Icons.auto_mode_rounded, IconChipTone.blue),
    WriterPreference.onDevice: (Icons.memory_rounded, IconChipTone.green),
    WriterPreference.cloud: (Icons.cloud_outlined, IconChipTone.violet),
  };
}

/// A small review-tone chip under the choices.
class _Note extends StatelessWidget {
  final String text;
  final IconData icon;
  const _Note({super.key, required this.text, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SwStatusChip(text, icon: icon, tone: SwTone.review),
      ),
    );
  }
}
