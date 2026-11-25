import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/formatted_chat_response.dart';

void main() {
  testWidgets('source links show as numbered pills and report taps', (
    tester,
  ) async {
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormattedChatResponse(
            text: 'It was 198 mg/dL [2], earlier 212 mg/dL [1][3].',
            onSourceLinkTap: taps.add,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('source-link-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('source-link-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('source-link-3')), findsOneWidget);
    expect(find.textContaining('[2]'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('source-link-2')));
    expect(taps, [2]);
  });
}
