import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/ai/writer/writer_preference.dart';
import '../../../core/ai/writer/writer_providers.dart';
import '../../../core/ai/writer/writer_selector.dart';
import '../../../core/database/models/consent_record.dart';
import '../../consent/presentation/consent_notice_sheet.dart';
import '../../consent/presentation/consent_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Privacy Center: who writes Ask answers. Choosing Google AI goes through
/// the `explain` consent notice first.
class AnswerWriterSection extends ConsumerWidget {
  const AnswerWriterSection({super.key});

  static const _copy = {
    WriterPreference.auto: (
      'Automatic',
      'Gemma on this phone when it can run it, otherwise Google AI.',
    ),
    WriterPreference.onDevice: (
      'On this phone (Gemma)',
      'Nothing leaves the phone. Needs the Gemma model below.',
    ),
    WriterPreference.cloud: (
      'Google AI (Gemini)',
      'Sends the de-identified question and test facts, never your reports.',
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('ANSWERS WRITTEN BY', style: AppTypography.eyebrow),
        const SizedBox(height: 6),
        Material(
          color: AppColors.soft,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
            child: RadioGroup<WriterPreference>(
              groupValue: choice,
              onChanged: choose,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final p in WriterPreference.values)
                    RadioListTile<WriterPreference>(
                      key: ValueKey('answer-writer-${p.value}'),
                      value: p,
                      contentPadding: const EdgeInsets.only(left: 4),
                      title: Text(_copy[p]!.$1, style: _title),
                      subtitle: Text(_copy[p]!.$2, style: _subtitle),
                    ),
                  if (choice == WriterPreference.cloud && !explainOn)
                    const _Note(
                      key: ValueKey('answer-writer-consent-off'),
                      text:
                          '"Explain results with Google AI" is off, so Gemma '
                          'writes answers when it can.',
                    ),
                  if (kAiPathOverride != 'auto')
                    const _Note(
                      text: 'This test build forces $kAiPathOverride answers.',
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  static const _title = TextStyle(
    fontFamily: AppTypography.fontSans,
    fontSize: 14,
    color: AppColors.bright,
  );
  static const _subtitle = TextStyle(
    fontFamily: AppTypography.fontSans,
    fontSize: 12,
    color: AppColors.softText,
  );
}

class _Note extends StatelessWidget {
  final String text;
  const _Note({super.key, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
    child: Text(
      text,
      style: const TextStyle(
        fontFamily: AppTypography.fontSans,
        fontSize: 12,
        color: AppColors.review,
      ),
    ),
  );
}
