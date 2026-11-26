import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/sw_cards.dart';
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

/// Why the user sees the review screen: a short chip label that carries the
/// privacy fact, its tone, and the full sentence (behind the info button).
class DraftBanner {
  final String label;
  final PathTone tone;
  final String detail;
  const DraftBanner({
    required this.label,
    required this.detail,
    this.tone = PathTone.neutral,
  });
}

/// Review screen for rows that are not saved yet: Gemini suggestions
/// (read_report on) or manual entry (read_report off). Laid out like the
/// design's `openReview`: screen bar, one card per row, save in the dock.
class DraftReviewScreen extends StatefulWidget {
  final List<DraftResult> initialRows;
  final DateTime initialReportDate;
  final String reportTitle;

  /// Why the user sees this screen (one chip + info button).
  final DraftBanner banner;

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
                  Row(
                    children: [
                      Flexible(
                        child: SwChip(
                          widget.banner.label,
                          key: const ValueKey('draft-banner'),
                          icon: widget.banner.tone == PathTone.cloud
                              ? Icons.cloud_outlined
                              : Icons.lock_outline,
                          tone: widget.banner.tone,
                        ),
                      ),
                      SwInfoButton(
                        onTap: () => showSwInfo(
                          context,
                          title: widget.banner.label,
                          points: [
                            SwInfoPoint(
                              icon: Icons.info_outline,
                              text: widget.banner.detail,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      SwChip(
                        DateFormat('d MMM yyyy').format(_date),
                        key: const ValueKey('draft-date'),
                        icon: Icons.event_outlined,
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
                ? 'Add a result to save'
                : 'Save $_completeCount',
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

/// One result row as a compact card: test name headline + remove, then
/// value, unit and range side by side, and a "Check" chip when flagged.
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
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 12),
      decoration: BoxDecoration(
        color: c.isLight ? c.surface : c.tile,
        borderRadius: BorderRadius.circular(c.isLight ? 22 : 16),
        border: c.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: ReviewField(
                  label: 'Test',
                  fieldKey: ValueKey('draft-test-$index'),
                  initialValue: row.testName,
                  onChanged: (v) {
                    row.testName = v;
                    onChanged();
                  },
                ),
              ),
              IconButton(
                key: ValueKey('draft-remove-$index'),
                tooltip: 'Remove this result',
                icon: Icon(Icons.delete_outline, color: c.textMuted, size: 20),
                onPressed: onRemove,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 9,
                  child: ReviewField(
                    label: 'Value',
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
                    label: 'Unit',
                    fieldKey: ValueKey('draft-unit-$index'),
                    initialValue: row.unit,
                    onChanged: (v) => row.unit = v,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  flex: 12,
                  child: ReviewField(
                    label: 'Range',
                    fieldKey: ValueKey('draft-range-$index'),
                    initialValue: row.refText,
                    onChanged: (v) => row.refText = v,
                  ),
                ),
              ],
            ),
          ),
          if (row.check != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: SwStatusChip(
                'Check',
                key: ValueKey('draft-check-$index'),
                icon: Icons.visibility_outlined,
                tone: SwTone.review,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
