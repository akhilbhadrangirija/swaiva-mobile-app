import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/paper_card.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../vault/presentation/vault_providers.dart';
import '../domain/observation_edit.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Human-in-the-Loop Review Screen matching the Swaiva HTML reference design.
class ReviewScreen extends ConsumerStatefulWidget {
  final ObservationEntry observation;

  const ReviewScreen({super.key, required this.observation});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  late TextEditingController _valueController;
  late TextEditingController _unitController;
  late TextEditingController _testNameController;
  late TextEditingController _refRangeController;

  @override
  void initState() {
    super.initState();
    _valueController = TextEditingController(
      text: widget.observation.valueText,
    );
    _unitController = TextEditingController(
      text: widget.observation.unit ?? '',
    );
    _testNameController = TextEditingController(
      text: widget.observation.rawTestName,
    );
    _refRangeController = TextEditingController(
      text: widget.observation.refRangeRaw ?? '',
    );
  }

  @override
  void dispose() {
    _valueController.dispose();
    _unitController.dispose();
    _testNameController.dispose();
    _refRangeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final obs = widget.observation;
    final isLowConfidence = obs.confidence < 0.85;
    final pct = (obs.confidence * 100).toInt();
    // `.rrow.flag`: warn colours for a row that needs a closer look.
    final labelColor = isLowConfidence ? c.warnFg : null;

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenBar(
              title: 'Review extracted facts',
              subtitle: isLowConfidence
                  ? 'Flagged: value needs your verification'
                  : 'Confidence: $pct%',
              close: true,
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  const PathBanner(
                    icon: Icons.lock_outline,
                    tone: PathTone.local,
                    text:
                        'Read entirely on this phone. Every value is linked to '
                        'the exact spot on the page it came from.',
                  ),
                  const SizedBox(height: 4),
                  Container(
                    margin: const EdgeInsets.only(top: 9),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isLowConfidence
                          ? c.warnBg
                          : (c.isLight ? c.surface : c.tile),
                      borderRadius: BorderRadius.circular(c.isLight ? 22 : 16),
                      border: c.isLight
                          ? null
                          : Border.all(
                              color: isLowConfidence ? c.warnBorder : c.line,
                            ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Eyebrow(
                                obs.canonicalCode,
                                color: labelColor,
                              ),
                            ),
                            SwaivaBadge(
                              text: isLowConfidence
                                  ? 'CHECK · $pct%'
                                  : '$pct% MATCH',
                              type: isLowConfidence
                                  ? BadgeType.review
                                  : BadgeType.ok,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ReviewField(
                          label: 'TEST NAME (AUTO-DETECTED)',
                          labelColor: labelColor,
                          controller: _testNameController,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 16,
                              child: ReviewField(
                                label: 'RANGE ON REPORT',
                                labelColor: labelColor,
                                controller: _refRangeController,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              flex: 9,
                              child: ReviewField(
                                label: 'VALUE',
                                labelColor: labelColor,
                                controller: _valueController,
                                isNumeric: true,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              flex: 9,
                              child: ReviewField(
                                label: 'UNIT',
                                labelColor: labelColor,
                                controller: _unitController,
                              ),
                            ),
                          ],
                        ),
                        if (isLowConfidence) ...[
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                                color: c.warnFg,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Needs Human-in-the-Loop Review',
                                      style: AppTypography.cardTitle.copyWith(
                                        fontSize: 13,
                                        color: c.warnFg,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'The extracted number “${obs.valueText}” '
                                      'did not match OCR tokens with high '
                                      'confidence. Compare with your report '
                                      'and adjust if needed.',
                                      style: AppTypography.cardSub.copyWith(
                                        color: c.warnFg,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Where the value came from.
                  PaperCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Eyebrow('Extracted provenance', onPaper: true),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Page ${obs.pageNum} · Bounding box verified',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.cardSub.copyWith(
                                  color: c.paperBody,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SwaivaBadge(
                              onPaper: true,
                              text: obs.abnormalFlag.name.toUpperCase(),
                              type: obs.abnormalFlag == AbnormalFlag.high
                                  ? BadgeType.high
                                  : (obs.abnormalFlag == AbnormalFlag.low
                                        ? BadgeType.low
                                        : BadgeType.normal),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Confidence bar
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: Container(
                            height: 4,
                            color: c.paperLine,
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: obs.confidence.clamp(0.0, 1.0),
                              child: Container(
                                color: isLowConfidence
                                    ? c.paperReviewFg
                                    : c.paperOkFg,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SwDock(
        children: [
          SwButton(
            'Save to vault',
            icon: Icons.check_rounded,
            onPressed: _saveAndVerify,
          ),
        ],
      ),
    );
  }

  void _saveAndVerify() {
    final updatedObservation = ObservationEdit.apply(
      widget.observation,
      valueText: _valueController.text,
      unit: _unitController.text,
      testName: _testNameController.text,
      refRange: _refRangeController.text,
    );

    final db = ref.read(databaseProvider);

    final profileId = ref.read(activeProfileIdProvider);
    db.updateObservation(updatedObservation, profileId: profileId);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Fact verified and saved to encrypted vault.'),
      ),
    );

    Navigator.pop(context, true);
  }
}

/// A labelled input in a review row (`.rrow label` + `.rrow input`): mono
/// 9px label, 13.5px field. Pass [controller], or [initialValue] with
/// [onChanged]; [fieldKey] goes on the text field.
class ReviewField extends StatelessWidget {
  final String label;
  final Color? labelColor;
  final TextEditingController? controller;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final bool isNumeric;
  final Key? fieldKey;

  const ReviewField({
    super.key,
    required this.label,
    this.labelColor,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.isNumeric = false,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(c.isLight ? 12 : 10),
      borderSide: BorderSide(color: color),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppTypography.fontMono,
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.72,
            color: labelColor ?? c.textMuted,
          ),
        ),
        const SizedBox(height: 4),
        TextFormField(
          key: fieldKey,
          controller: controller,
          initialValue: initialValue,
          onChanged: onChanged,
          keyboardType: isNumeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          cursorColor: c.focus,
          style: TextStyle(
            fontFamily: AppTypography.fontSans,
            fontSize: 13.5,
            color: c.text,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: c.field,
            border: border(c.line),
            enabledBorder: border(c.line),
            focusedBorder: border(c.focus),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 11,
            ),
          ),
        ),
      ],
    );
  }
}
