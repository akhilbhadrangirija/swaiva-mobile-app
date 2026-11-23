import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/formatted_chat_response.dart';

void main() {
  group('FormattedChatResponse Widget Tests', () {
    testWidgets('Renders markdown bold, bullets, numbers with units, and flag badges', (
      WidgetTester tester,
    ) async {
      const sampleText = '''
Based on your health records, here is your summary:

• Fasting Blood Sugar: 105 mg/dL [Ref: 70 - 100] (HIGH) on 2026-01-05
• HbA1c: 6.8% [Ref: 4.0 - 5.6] (HIGH) on 2026-01-05
• Total Cholesterol: 185 mg/dL [Ref: 125 - 200] on 2025-06-15

Note: Please consult your doctor for personalized clinical evaluation.
''';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FormattedChatResponse(text: sampleText),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify paragraphs and text content are present
      expect(find.textContaining('Based on your health records'), findsOneWidget);
      expect(find.textContaining('105 mg/dL'), findsWidgets);
      expect(find.textContaining('6.8%'), findsWidgets);
      expect(find.textContaining('185 mg/dL'), findsWidgets);

      // Verify flag pills are rendered as distinct widgets
      expect(find.text('HIGH'), findsNWidgets(2));

      // Verify reference range badge is rendered
      expect(find.text('Ref: 70 - 100'), findsOneWidget);

      // Verify Note block icon is present
      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      expect(find.textContaining('consult your doctor'), findsOneWidget);
    });

    testWidgets('Renders markdown headings and bold text cleanly', (WidgetTester tester) async {
      const markdownSample = '''
# Lab Summary
You had **3 recent reports** evaluated.
*Values remain stable over time.*
''';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FormattedChatResponse(text: markdownSample),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Lab Summary'), findsOneWidget);
      expect(find.textContaining('3 recent reports'), findsOneWidget);
      expect(find.textContaining('Values remain stable'), findsOneWidget);
    });
  });
}
