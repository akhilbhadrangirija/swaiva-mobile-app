import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/theme/swaiva_colors.dart';
import 'package:swaiva_app/core/ai/ai_engine_types.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/qa/domain/models/structured_health_response.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/calculation_details_card.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/health_chat_message.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/lab_trend_section.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/medical_disclaimer_card.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/source_citation_section.dart';
import 'package:swaiva_app/features/qa/presentation/widgets/trend_insight_card.dart';

void main() {
  group('HealthChatMessage Redesign Widget Tests', () {
    testWidgets(
      'Renders structured lab trend section with common reference range once',
      (WidgetTester tester) async {
        final msg = ChatMessageEntry(
          id: 'msg-common-ref',
          role: 'assistant',
          content:
              'Looking across your recent lab reports, here is your fasting glucose history:\n\n'
              '• Fasting Blood Sugar: 95 mg/dL [Ref: 70 - 99] on 2025-02-20 (SRL Diagnostics)\n'
              '• Fasting Blood Sugar: 104 mg/dL [Ref: 70 - 99] on 2025-08-10 (Apollo Diagnostics)\n'
              '• Fasting Blood Sugar: 110 mg/dL [Ref: 70 - 99] on 2026-01-15 (Dr. Lal PathLabs)\n\n'
              'Trend Summary: Overall, your levels increased by +6.0 mg/dL (5.8%) across these reports.\n\n'
              'Note: This is an objective summary of past lab reports.',
          createdAt: 1770000000000,
          citations: [
            CitedFact(
              statement: 'Fasting Blood Sugar: 95 mg/dL [Ref: 70 - 99] on 2025-02-20 (SRL Diagnostics)',
              observationId: 'obs-1',
              documentId: 'doc-srl-1',
              pageNum: 1,
              boundingBox: [0.1, 0.2, 0.8, 0.25],
            ),
            CitedFact(
              statement: 'Fasting Blood Sugar: 104 mg/dL [Ref: 70 - 99] on 2025-08-10 (Apollo Diagnostics)',
              observationId: 'obs-2',
              documentId: 'doc-apollo-1',
              pageNum: 1,
              boundingBox: [0.1, 0.3, 0.8, 0.35],
            ),
            CitedFact(
              statement: 'Fasting Blood Sugar: 110 mg/dL [Ref: 70 - 99] on 2026-01-15 (Dr. Lal PathLabs)',
              observationId: 'obs-3',
              documentId: 'doc-lal-1',
              pageNum: 1,
              boundingBox: [0.1, 0.4, 0.8, 0.45],
            ),
          ],
          trend: ChatTrendSummary(
            canonicalCode: 'GLUCOSE_FASTING',
            testName: 'Fasting Blood Sugar',
            unit: 'mg/dL',
            deltaFromPrevious: 6.0,
            percentChangeFromPrevious: 5.769,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: HealthChatMessage(
                  message: msg,
                  fallbackEngine: AiInferenceEngine.deterministicEngine,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify Lab Trend Section rendered
        expect(find.byType(LabTrendSection), findsOneWidget);
        expect(find.text('Fasting Blood Sugar History'), findsOneWidget);

        // Verify reference range is rendered ONCE at the header
        expect(find.text('Reference range: '), findsOneWidget);
        expect(find.text('70 - 99'), findsOneWidget);

        // Verify prominent values
        expect(find.text('95 mg/dL'), findsOneWidget);
        expect(find.text('104 mg/dL'), findsOneWidget);
        expect(find.text('110 mg/dL'), findsOneWidget);

        // Verify subtle status pills
        expect(find.text('Normal'), findsOneWidget);
        expect(find.text('Above range'), findsNWidgets(2));

        // Verify single Trend Insight Card (NOT duplicated)
        expect(find.byType(TrendInsightCard), findsOneWidget);
        expect(find.text('+6 mg/dL'), findsOneWidget);
        expect(find.textContaining('104 → 110 mg/dL · +5.8%'), findsOneWidget);
        expect(
          find.textContaining('Across all 3 readings: 95 → 110 mg/dL · +15'),
          findsOneWidget,
        );

        // Verify "CALCULATED TREND · ON-DEVICE MATH" banner is NOT shown by default
        expect(find.text('CALCULATED TREND · ON-DEVICE MATH'), findsNothing);

        // Calculation and sources sit in one collapsed "Details" expander
        expect(find.byType(CalculationDetailsCard), findsNothing);
        expect(find.byType(SourceCitationSection), findsNothing);
        expect(find.text('Sources (3)'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('answer-details')));
        await tester.pumpAndSettle();
        expect(find.byType(CalculationDetailsCard), findsOneWidget);
        expect(find.text('How was this calculated?'), findsOneWidget);

        // Verify Source Citations section
        expect(find.byType(SourceCitationSection), findsOneWidget);
        expect(find.text('Sources (3)'), findsOneWidget);

        // The disclaimer is one tap away behind the info button
        expect(find.byType(MedicalDisclaimerCard), findsOneWidget);
        expect(
          find.textContaining('objective summary of your uploaded lab reports'),
          findsNothing,
        );
        await tester.ensureVisible(find.byTooltip('Medical disclaimer'));
        await tester.tap(find.byTooltip('Medical disclaimer'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('objective summary of your uploaded lab reports'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Tapping expandable calculation details reveals deterministic formula',
      (WidgetTester tester) async {
        const details =
            'Computed deterministically in Dart:\n• Latest (110 mg/dL) − Previous (104 mg/dL) = +6.0 mg/dL (+5.8%).';

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: CalculationDetailsCard(details: details)),
          ),
        );
        await tester.pumpAndSettle();

        // Initially collapsed: formula text is hidden
        expect(find.textContaining('Computed deterministically'), findsNothing);

        // Tap trigger to expand
        await tester.tap(find.text('How was this calculated?'));
        await tester.pumpAndSettle();

        // Expanded: formula text is visible
        expect(
          find.textContaining('Computed deterministically'),
          findsOneWidget,
        );
        expect(find.textContaining('+6.0 mg/dL'), findsOneWidget);

        // Tap again to collapse
        await tester.tap(find.text('How was this calculated?'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Computed deterministically'), findsNothing);
      },
    );

    testWidgets(
      'Source citations section expands, collapses, and handles navigation',
      (WidgetTester tester) async {
        SourceCitationModel? tappedSource;

        final sources = [
          const SourceCitationModel(
            index: 1,
            labName: 'SRL Diagnostics',
            pageNum: 1,
            documentId: 'doc-srl-1',
            boundingBox: [0.1, 0.2, 0.8, 0.25],
          ),
          const SourceCitationModel(
            index: 2,
            labName: 'Apollo Diagnostics',
            pageNum: 2,
            documentId: 'doc-apollo-1',
            boundingBox: [0.1, 0.3, 0.8, 0.35],
          ),
          const SourceCitationModel(
            index: 3,
            labName: 'Dr. Lal PathLabs',
            pageNum: 1,
            documentId: 'doc-lal-1',
            boundingBox: [0.1, 0.4, 0.8, 0.45],
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SourceCitationSection(
                sources: sources,
                initialExpanded: false,
                onSourceTap: (src) => tappedSource = src,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Header is rendered with count
        expect(find.text('Sources (3)'), findsOneWidget);
        expect(find.text('Show'), findsOneWidget);

        // Since collapsed, individual source tiles are not shown
        expect(
          find.textContaining('SRL Diagnostics · Undated · Page 1'),
          findsNothing,
        );

        // Tap header to expand
        await tester.tap(find.text('Sources (3)'));
        await tester.pumpAndSettle();

        // Expanded: source tiles are visible
        expect(find.text('Collapse'), findsOneWidget);
        expect(
          find.textContaining('SRL Diagnostics · Undated · Page 1'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Apollo Diagnostics · Undated · Page 2'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Dr. Lal PathLabs · Undated · Page 1'),
          findsOneWidget,
        );

        // Tap on Apollo Diagnostics source tile to trigger navigation callback
        await tester.tap(find.textContaining('Apollo Diagnostics'));
        await tester.pumpAndSettle();

        expect(tappedSource, isNotNull);
        expect(tappedSource!.documentId, 'doc-apollo-1');
        expect(tappedSource!.pageNum, 2);
      },
    );

    testWidgets('Renders cleanly without overflow in dark and light themes', (
      WidgetTester tester,
    ) async {
      final errors = <FlutterErrorDetails>[];
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        errors.add(details);
        originalOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = originalOnError);

      tester.view.physicalSize = const Size(360, 800); // Small Android screen
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final msg = ChatMessageEntry(
        id: 'msg-theme-test',
        role: 'assistant',
        content: 'Long report summary.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement: 'Glycosylated Hemoglobin (HbA1c): 6.8% (HIGH) [Ref: 4.0 - 5.6] on 2026-01-05 (Dr. Lal PathLabs National Reference Laboratory)',
            observationId: 'obs-long',
            documentId: 'doc-long',
            pageNum: 1,
            boundingBox: [],
          ),
          CitedFact(
            statement: 'Glycosylated Hemoglobin (HbA1c): 6.2% (HIGH) [Ref: 4.0 - 5.6] on 2025-06-15 (Apollo Specialty Hospitals Diagnostics Center)',
            observationId: 'obs-long-2',
            documentId: 'doc-long-2',
            pageNum: 1,
            boundingBox: [],
          ),
        ],
      );

      // Test 1: Light Theme
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: SingleChildScrollView(child: HealthChatMessage(message: msg)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LabTrendSection), findsOneWidget);

      // Test 2: Dark Theme
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SingleChildScrollView(child: HealthChatMessage(message: msg)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LabTrendSection), findsOneWidget);
    });

    testWidgets(
      'Non-lab conversational responses render without empty lab sections',
      (WidgetTester tester) async {
        final greetingMsg = ChatMessageEntry(
          id: 'msg-conversational',
          role: 'assistant',
          content: 'Hello! I am **Swaiva**, your private on-device health companion.\n\nHow can I help you today?',
          createdAt: 1770000000000,
          citations: [],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: HealthChatMessage(message: greetingMsg)),
          ),
        );
        await tester.pumpAndSettle();

        // Conversational message displays narrative content
        expect(find.textContaining('Swaiva'), findsWidgets);

        // No lab table, trend card, or calculation details
        expect(find.byType(LabTrendSection), findsNothing);
        expect(find.byType(TrendInsightCard), findsNothing);
        expect(find.byType(CalculationDetailsCard), findsNothing);
        expect(find.byType(SourceCitationSection), findsNothing);

        // Medical disclaimer card remains present and subtle
        expect(find.byType(MedicalDisclaimerCard), findsOneWidget);
      },
    );

    testWidgets(
      'Text colors inside HealthChatMessage meet WCAG AA contrast on the answer card in both themes',
      (WidgetTester tester) async {
        double relativeLuminance(Color color) {
          double channelLuminance(double c) {
            return c <= 0.03928
                ? c / 12.92
                : pow((c + 0.055) / 1.055, 2.4).toDouble();
          }

          final r = channelLuminance(color.r);
          final g = channelLuminance(color.g);
          final b = channelLuminance(color.b);
          return 0.2126 * r + 0.7152 * g + 0.0722 * b;
        }

        double contrastRatio(Color fg, Color bg) {
          final l1 = relativeLuminance(fg);
          final l2 = relativeLuminance(bg);
          final lighter = l1 > l2 ? l1 : l2;
          final darker = l1 > l2 ? l2 : l1;
          return (lighter + 0.05) / (darker + 0.05);
        }

        final msg = ChatMessageEntry(
          id: 'msg-contrast-test',
          role: 'assistant',
          content:
              '• Fasting Blood Sugar: 95 mg/dL [Ref: 70 - 99] on 2025-02-20 (SRL Diagnostics)\n'
              '• Fasting Blood Sugar: 110 mg/dL [Ref: 70 - 99] on 2026-01-15 (Dr. Lal PathLabs)\n\n'
              'Trend Summary: Increased by +15.0 mg/dL (15.8%).',
          createdAt: 1770000000000,
          citations: [
            CitedFact(
              statement: 'Fasting Blood Sugar: 95 mg/dL on 2025-02-20',
              observationId: 'obs-1',
              documentId: 'doc-1',
              pageNum: 1,
              boundingBox: [],
            ),
          ],
          trend: ChatTrendSummary(
            canonicalCode: 'GLUCOSE_FASTING',
            testName: 'Fasting Blood Sugar',
            unit: 'mg/dL',
            deltaFromPrevious: 15.0,
            percentChangeFromPrevious: 15.78,
          ),
        );

        // The answer card is a surface card on dark and a filled card on
        // light (D-038 restyle); check every text colour against its fill.
        for (final palette in [SwaivaColors.dark, SwaivaColors.light]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: (palette.isLight ? ThemeData.light() : ThemeData.dark())
                  .copyWith(extensions: [palette]),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: HealthChatMessage(message: msg),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('answer-details')));
          await tester.pumpAndSettle();

          final textWidgets = tester.widgetList<Text>(find.byType(Text));
          int checkedCount = 0;

          for (final text in textWidgets) {
            final color = text.style?.color;
            if (color != null && color.a > 0.5) {
              final ratio = contrastRatio(color, palette.answerBg);
              final fontSize = text.style?.fontSize ?? 14.0;
              final isLargeText = fontSize >= 18.0;

              // WCAG AA: >= 4.5:1 for normal text, >= 3.0:1 for large text
              final minRatio = isLargeText ? 3.0 : 4.5;
              expect(
                ratio,
                greaterThanOrEqualTo(minRatio),
                reason:
                    'Text "${text.data}" (color: $color, size: $fontSize) fails WCAG AA on the answer card '
                    '(${palette.isLight ? 'light' : 'dark'}). Ratio: $ratio < $minRatio',
              );
              checkedCount++;
            }
          }

          expect(checkedCount, greaterThanOrEqualTo(10));
        }
      },
    );
  });
}
