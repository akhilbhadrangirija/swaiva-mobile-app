import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/paper_card.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../../shared/widgets/swaiva_icon_button.dart';
import '../../vault/presentation/vault_providers.dart';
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
    final isLowConfidence = widget.observation.confidence < 0.85;

    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: SwaivaIconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Review extracted facts',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.bright,
              ),
            ),
            Text(
              isLowConfidence
                  ? 'Flagged: value needs your verification'
                  : 'Confidence: ${(widget.observation.confidence * 100).toInt()}%',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 12,
                color: isLowConfidence ? AppColors.review : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Shield banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0x1F3D9A7A),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_outline, size: 15, color: Color(0xFF8FE0BD)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Read entirely on this phone. Every value is linked to the exact spot on the page it came from.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12,
                        height: 1.45,
                        color: Color(0xFF8FE0BD),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Low confidence banner
            if (isLowConfidence) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x1AD3A21C),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x4DD3A21C)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: AppColors.review,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Needs Human-in-the-Loop Review',
                            style: TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.review,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'The extracted number “${widget.observation.valueText}” did not match OCR tokens with high confidence. Compare with your report and adjust if needed.',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 12,
                              height: 1.45,
                              color: Color(0xFFDCE7EF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Editable Field: Test Name
            _buildField(
              label: 'TEST NAME (AUTO-DETECTED)',
              controller: _testNameController,
            ),
            const SizedBox(height: 10),

            // Two-column row: Value & Unit
            Row(
              children: [
                Expanded(
                  child: _buildField(
                    label: 'VALUE',
                    controller: _valueController,
                    isNumeric: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildField(
                    label: 'UNIT',
                    controller: _unitController,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Editable Field: Reference Range
            _buildField(
              label: 'REFERENCE RANGE',
              controller: _refRangeController,
            ),
            const SizedBox(height: 14),

            // Paper Card: Current Fact Summary
            PaperCard(
              padding: const EdgeInsets.all(16),
              borderRadius: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'EXTRACTED PROVENANCE',
                    style: AppTypography.eyebrowDark,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.observation.canonicalCode,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.paperStrong,
                            ),
                          ),
                          Text(
                            'Page ${widget.observation.pageNum} · Bounding box verified',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 9,
                              color: AppColors.paperBody,
                            ),
                          ),
                        ],
                      ),
                      SwaivaBadge(
                        text: widget.observation.abnormalFlag.name
                            .toUpperCase(),
                        type:
                            widget.observation.abnormalFlag == AbnormalFlag.high
                            ? BadgeType.high
                            : (widget.observation.abnormalFlag ==
                                      AbnormalFlag.low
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
                      width: double.infinity,
                      color: const Color(0x1F1F3447),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: widget.observation.confidence.clamp(
                          0.0,
                          1.0,
                        ),
                        child: Container(
                          color: isLowConfidence
                              ? AppColors.review
                              : AppColors.ok,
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
      bottomSheet: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        decoration: const BoxDecoration(
          color: Color(0xEB0B0E12),
          border: Border(top: BorderSide(color: Color(0x1FCADDEF))),
        ),
        child: ElevatedButton.icon(
          onPressed: _saveAndVerify,
          icon: const Icon(Icons.check_circle_outline, size: 16),
          label: const Text('Save to vault'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.blue,
            foregroundColor: AppColors.ink,
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: const TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required String label,
    required TextEditingController controller,
    bool isNumeric = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: AppTypography.fontMono,
            fontSize: 8,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.8,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          keyboardType: isNumeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          style: const TextStyle(
            fontFamily: AppTypography.fontSans,
            fontSize: 12,
            color: AppColors.bright,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0x0AFFFFFF),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: Color(0x24CADDEF)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: Color(0x24CADDEF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: AppColors.electric),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
          ),
        ),
      ],
    );
  }

  void _saveAndVerify() {
    final updatedText = _valueController.text.trim();
    final updatedUnit = _unitController.text.trim();
    final updatedTest = _testNameController.text.trim();
    final updatedRef = _refRangeController.text.trim();

    final numericVal = double.tryParse(
      updatedText.replaceAll(RegExp(r'[^\d.]'), ''),
    );

    final updatedObservation = widget.observation.copyWith(
      valueText: updatedText,
      valueNumeric: numericVal,
      unit: updatedUnit.isNotEmpty ? updatedUnit : widget.observation.unit,
      rawTestName: updatedTest.isNotEmpty
          ? updatedTest
          : widget.observation.rawTestName,
      refRangeRaw: updatedRef.isNotEmpty
          ? updatedRef
          : widget.observation.refRangeRaw,
      isUserVerified: true,
      confidence: 1.0,
    );

    final db = ref.read(databaseProvider);

    final profileId = ref.read(activeProfileIdProvider);
    db.updateObservation(updatedObservation, profileId: profileId);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Fact verified and saved to encrypted vault.'),
        backgroundColor: AppColors.soft,
      ),
    );

    Navigator.pop(context, true);
  }
}
