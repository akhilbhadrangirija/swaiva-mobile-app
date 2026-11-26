import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/sw_cards.dart';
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
              title: 'Check value',
              close: true,
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      SwStatusChip(
                        isLowConfidence ? 'Check · $pct%' : '$pct% match',
                        icon: isLowConfidence
                            ? Icons.visibility_outlined
                            : Icons.check_circle_outline,
                        tone: isLowConfidence ? SwTone.review : SwTone.ok,
                      ),
                      const SwChip(
                        'On this phone',
                        icon: Icons.lock_outline,
                        tone: PathTone.local,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SwTile(
                    padding: const EdgeInsets.all(12),
                    color: isLowConfidence ? c.warnBg : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isLowConfidence) ...[
                          Row(
                            children: [
                              const SwStatusChip(
                                'Check this value',
                                icon: Icons.warning_amber_rounded,
                                tone: SwTone.review,
                              ),
                              SwInfoButton(
                                onTap: () => showSwInfo(
                                  context,
                                  title: 'Check this value',
                                  points: [
                                    SwInfoPoint(
                                      icon: Icons.warning_amber_rounded,
                                      text:
                                          'The number "${obs.valueText}" did '
                                          'not match the report text with '
                                          'high confidence.',
                                    ),
                                    const SwInfoPoint(
                                      icon: Icons.edit_outlined,
                                      text:
                                          'Compare it with your report and '
                                          'adjust if needed.',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                        ],
                        ReviewField(
                          label: 'Test',
                          labelColor: labelColor,
                          controller: _testNameController,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 9,
                              child: ReviewField(
                                label: 'Value',
                                labelColor: labelColor,
                                controller: _valueController,
                                isNumeric: true,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              flex: 9,
                              child: ReviewField(
                                label: 'Unit',
                                labelColor: labelColor,
                                controller: _unitController,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              flex: 12,
                              child: ReviewField(
                                label: 'Range',
                                labelColor: labelColor,
                                controller: _refRangeController,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Where the value came from.
                  const SizedBox(height: 10),
                  SwTile(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            SwChip(
                              'Page ${obs.pageNum}',
                              icon: Icons.description_outlined,
                            ),
                            const Spacer(),
                            SwaivaBadge(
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
                            color: c.line,
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: obs.confidence.clamp(0.0, 1.0),
                              child: Container(
                                color: isLowConfidence ? c.reviewFg : c.okFg,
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

    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));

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
  final Color? borderColor;

  const ReviewField({
    super.key,
    required this.label,
    this.labelColor,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.isNumeric = false,
    this.fieldKey,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppTypography.fontSans,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.66,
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
            border: border(borderColor ?? c.line),
            enabledBorder: border(borderColor ?? c.line),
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
