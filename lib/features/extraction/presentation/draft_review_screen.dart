import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../domain/draft_result.dart';

/// Result of the review: rows to save and the report date, or null if the
/// user cancelled (nothing is saved).
class DraftReviewResult {
  final List<DraftResult> rows;
  final DateTime reportDate;
  const DraftReviewResult(this.rows, this.reportDate);
}

/// Review screen for rows that are not saved yet: Gemini suggestions
/// (read_report on) or manual entry (read_report off).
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.bright,
        title: const Text('Check results'),
        leading: IconButton(
          key: const ValueKey('draft-cancel'),
          icon: const Icon(Icons.close),
          tooltip: 'Cancel without saving',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          Text(widget.reportTitle, style: AppTypography.eyebrow),
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('draft-banner'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              widget.banner,
              style: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 13,
                color: AppColors.bright,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event, color: AppColors.blue),
            title: const Text('Report date',
                style: TextStyle(color: AppColors.softText, fontSize: 12)),
            subtitle: Text(
              DateFormat('d MMM yyyy').format(_date),
              style: const TextStyle(color: AppColors.bright, fontSize: 15),
            ),
            trailing: TextButton(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(1990),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _date = picked);
              },
              child: const Text('Change'),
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
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('draft-add-row'),
            onPressed: () => setState(() => _rows.add(DraftResult())),
            icon: const Icon(Icons.add),
            label: const Text('Add a result'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            key: const ValueKey('draft-save'),
            onPressed: _completeCount == 0
                ? null
                : () => Navigator.of(context).pop(DraftReviewResult(
                      _rows.where((r) => r.isComplete).toList(),
                      _date,
                    )),
            child: Text(_completeCount == 0
                ? 'Add a test and value to save'
                : 'Save $_completeCount ${_completeCount == 1 ? 'result' : 'results'}'),
          ),
        ),
      ),
    );
  }
}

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
    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      isDense: true,
      labelStyle: const TextStyle(color: AppColors.softText),
    );
    const style = TextStyle(color: AppColors.bright, fontSize: 14);

    return Card(
      color: AppColors.soft,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('draft-test-$index'),
                    initialValue: row.testName,
                    style: style,
                    decoration: deco('Test'),
                    onChanged: (v) {
                      row.testName = v;
                      onChanged();
                    },
                  ),
                ),
                IconButton(
                  key: ValueKey('draft-remove-$index'),
                  tooltip: 'Remove this result',
                  icon: const Icon(Icons.delete_outline, color: AppColors.muted),
                  onPressed: onRemove,
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('draft-value-$index'),
                    initialValue: row.valueText,
                    style: style,
                    decoration: deco('Value'),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (v) {
                      row.valueText = v;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('draft-unit-$index'),
                    initialValue: row.unit,
                    style: style,
                    decoration: deco('Unit'),
                    onChanged: (v) => row.unit = v,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('draft-range-$index'),
                    initialValue: row.refText,
                    style: style,
                    decoration: deco('Range'),
                    onChanged: (v) => row.refText = v,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
