import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/theme/swaiva_colors.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/presentation/draft_review_screen.dart';

/// Issue 007, plan step 5 (D-047): a draft row whose value looks misread
/// asks the person to check it; saving is still allowed.
void main() {
  Future<List<DraftReviewResult?>> pump(
    WidgetTester tester,
    List<DraftResult> rows, {
    SwaivaColors colors = SwaivaColors.dark,
  }) async {
    final results = <DraftReviewResult?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [colors]),
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async => results.add(
              await Navigator.of(context).push<DraftReviewResult>(
                MaterialPageRoute(
                  builder: (_) => DraftReviewScreen(
                    initialRows: rows,
                    initialReportDate: DateTime(2026, 11, 20),
                    reportTitle: 'Kidney panel',
                    banner: const DraftBanner(
                      label: 'Read on this phone',
                      detail: 'Read on this phone.',
                    ),
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  DraftResult row(String name, String value, {String? check}) => DraftResult(
    testName: name,
    valueText: value,
    unit: 'mg/dL',
    refText: '0.55-1.1',
    source: DraftSource.onDevice,
    check: check,
  );

  const hint = 'Check';

  testWidgets('shows the hint only on flagged rows', (tester) async {
    await pump(tester, [
      row('Serum Creatinine', '84', check: 'far outside the printed range'),
      row('Serum Urea', '53.2'),
    ]);
    expect(find.text(hint), findsOneWidget);
    expect(find.byKey(const ValueKey('draft-check-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('draft-check-1')), findsNothing);
  });

  testWidgets('in the light theme too', (tester) async {
    await pump(tester, [
      row('Serum Creatinine', '84', check: 'far outside the printed range'),
    ], colors: SwaivaColors.light);
    expect(find.text(hint), findsOneWidget);
  });

  testWidgets('editing the value clears the hint', (tester) async {
    await pump(tester, [
      row('Serum Creatinine', '84', check: 'far outside the printed range'),
    ]);
    await tester.enterText(find.byKey(const ValueKey('draft-value-0')), '8.1');
    await tester.pump();
    expect(find.text(hint), findsNothing);
  });

  testWidgets('a flagged row can still be saved as it is', (tester) async {
    final results = await pump(tester, [
      row('Serum Creatinine', '84', check: 'far outside the printed range'),
    ]);
    await tester.tap(find.byKey(const ValueKey('draft-save')));
    await tester.pumpAndSettle();
    expect(results.single!.rows.single.valueText, '84');
  });
}
