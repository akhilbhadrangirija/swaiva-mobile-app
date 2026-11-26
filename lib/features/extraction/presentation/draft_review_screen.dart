import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/sw_components.dart';
import '../domain/draft_result.dart';
import 'review_screen.dart';

/// Result of the review: rows to save and the report date, or null if the
/// user cancelled (nothing is saved).
class DraftReviewResult {
  final List<DraftResult> rows;
  final DateTime reportDate;
  const DraftReviewResult(this.rows, this.reportDate);
}

/// Review screen for rows that are not saved yet: Gemini suggestions
/// (read_report on) or manual entry (read_report off). Laid out like the
/// design's `openReview`: screen bar, one card per row, save in the dock.
class DraftReviewScreen extends StatefulWidget {
  final List<DraftResult> initialRows;
  final DateTime initialReportDate;
  final String reportTitle;

  /// Why the user sees this screen (shown as a banner).
  final String banner;

  const DraftReviewScreen({
    super.key,
    required this.initialRows,
    required this.initialReportDate,
    required this.reportTitle,
    required this.banner,
  });

  @override
  State<DraftReviewScreen> createState() => _DraftReviewScreenState();
}

class _DraftReviewScreenState extends State<DraftReviewScreen> {
  late final List<DraftResult> _rows = widget.initialRows.isEmpty
      ? [DraftResult()]
      : List.of(widget.initialRows);
  late DateTime _date = widget.initialReportDate;

  int get _completeCount => _rows.where((r) => r.isComplete).length;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1990),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenBar(
              key: const ValueKey('draft-cancel'),
              title: 'Check results',
              subtitle: widget.reportTitle,
              close: true,
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Text(
                    widget.banner,
                    key: const ValueKey('draft-banner'),
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 13,
                      height: 1.5,
                      color: c.textSoft,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwTile(
                    onTap: _pickDate,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const IconChip(Icons.event_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Report date',
                                style: AppTypography.cardSub.copyWith(
                                  color: c.textMuted,
                                ),
                              ),
                              Text(
                                DateFormat('d MMM yyyy').format(_date),
                                style: AppTypography.cardTitle.copyWith(
                                  fontSize: 15,
                                  color: c.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: _pickDate,
                          style: TextButton.styleFrom(
                            foregroundColor: c.link,
                            minimumSize: const Size(44, 44),
                          ),
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < _rows.length; i++)
                    _RowEditor(
                      key: ObjectKey(_rows[i]),
                      index: i,
                      row: _rows[i],
                      onChanged: () => setState(() {}),
                      onRemove: () => setState(() => _rows.removeAt(i)),
                    ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SwButton.ghost(
                      'Add a result',
                      key: const ValueKey('draft-add-row'),
                      icon: Icons.add_rounded,
                      small: true,
                      expand: false,
                      onPressed: () => setState(() => _rows.add(DraftResult())),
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
            _completeCount == 0
                ? 'Add a test and value to save'
                : 'Save $_completeCount '
                      '${_completeCount == 1 ? 'result' : 'results'}',
            key: const ValueKey('draft-save'),
            icon: _completeCount == 0 ? null : Icons.check_rounded,
            onPressed: _completeCount == 0
                ? null
                : () => Navigator.of(context).pop(
                    DraftReviewResult(
                      _rows.where((r) => r.isComplete).toList(),
                      _date,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// `.rrow`: one result row: eyebrow + remove, test name, then range,
/// value and unit side by side.
class _RowEditor extends StatelessWidget {
  final int index;
  final DraftResult row;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const _RowEditor({
    super.key,
    required this.index,
    required this.row,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      decoration: BoxDecoration(
        color: c.isLight ? c.surface : c.tile,
        borderRadius: BorderRadius.circular(c.isLight ? 22 : 16),
        border: c.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow('Row ${index + 1}')),
              IconButton(
                key: ValueKey('draft-remove-$index'),
                tooltip: 'Remove this result',
                icon: Icon(Icons.delete_outline, color: c.textMuted, size: 20),
                onPressed: onRemove,
              ),
            ],
          ),
          ReviewField(
            label: 'TEST NAME',
            fieldKey: ValueKey('draft-test-$index'),
            initialValue: row.testName,
            onChanged: (v) {
              row.testName = v;
              onChanged();
            },
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 16,
                child: ReviewField(
                  label: 'RANGE ON REPORT',
                  fieldKey: ValueKey('draft-range-$index'),
                  initialValue: row.refText,
                  onChanged: (v) => row.refText = v,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                flex: 9,
                child: ReviewField(
                  label: 'VALUE',
                  fieldKey: ValueKey('draft-value-$index'),
                  initialValue: row.valueText,
                  isNumeric: true,
                  onChanged: (v) {
                    row.valueText = v;
                    // The person has looked at it.
                    row.check = null;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                flex: 9,
                child: ReviewField(
                  label: 'UNIT',
                  fieldKey: ValueKey('draft-unit-$index'),
                  initialValue: row.unit,
                  onChanged: (v) => row.unit = v,
                ),
              ),
            ],
          ),
          if (row.check != null) ...[
            const SizedBox(height: 8),
            _CheckHint(key: ValueKey('draft-check-$index')),
          ],
        ],
      ),
    );
  }
}

/// Under a pre-filled value that looks misread (D-047): a neutral ask to
/// compare it with the paper. Saving is still allowed.
class _CheckHint extends StatelessWidget {
  const _CheckHint({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: c.reviewBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.visibility_outlined, size: 16, color: c.reviewFg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Check this value against the report',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 13,
                height: 1.35,
                color: c.reviewFg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
