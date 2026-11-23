import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/home/presentation/home_screen.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/dashed_rrect_painter.dart';

void main() {
  group('HomeScreen Add a Report Card Widget Tests', () {
    late AppDatabase testDb;

    setUp(() {
      testDb = AppDatabase.openInMemory();
    });

    tearDown(() {
      testDb.dispose();
    });

    Widget createHomeScreenWrapper({
      VoidCallback? onScanTap,
      VoidCallback? onUploadTap,
    }) {
      return ProviderScope(
        overrides: [databaseProvider.overrideWithValue(testDb)],
        child: MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              onScanTap: onScanTap,
              onUploadTap: onUploadTap,
            ),
          ),
        ),
      );
    }

    testWidgets(
      'renders Add a report card with active buttons and correct copy',
      (WidgetTester tester) async {
        await tester.pumpWidget(createHomeScreenWrapper());
        await tester.pumpAndSettle();

        // 1. Verify Card Header & Subtitle
        expect(find.text('Add a report'), findsOneWidget);
        expect(
          find.text(
            'Lab PDFs, prescriptions, discharge notes · encrypted on arrival',
          ),
          findsOneWidget,
        );

        // 2. Verify Buttons Exist
        final scanBtnFinder = find.widgetWithText(ElevatedButton, 'Scan report');
        final uploadBtnFinder = find.widgetWithText(
          OutlinedButton,
          'Upload PDF/image',
        );

        expect(scanBtnFinder, findsOneWidget);
        expect(uploadBtnFinder, findsOneWidget);

        // 3. Verify Buttons are enabled (onPressed is not null even without callbacks passed)
        final ElevatedButton scanBtn = tester.widget<ElevatedButton>(scanBtnFinder);
        final OutlinedButton uploadBtn =
            tester.widget<OutlinedButton>(uploadBtnFinder);

        expect(scanBtn.onPressed, isNotNull);
        expect(uploadBtn.onPressed, isNotNull);

        // 4. Verify DashedRRectPainter is used with primary gradient matching floating button
        expect(find.byType(CustomPaint), findsWidgets);
        final customPaintFinder = find.ancestor(
          of: find.text('Add a report'),
          matching: find.byType(CustomPaint),
        );
        expect(customPaintFinder, findsWidgets);
        final CustomPaint customPaint =
            tester.widget<CustomPaint>(customPaintFinder.first);
        final DashedRRectPainter painter =
            customPaint.painter as DashedRRectPainter;
        expect(painter.gradient, isNotNull);

        // 5. Verify Scan report button uses primary gradient matching floating button
        final inkFinder = find.descendant(
          of: scanBtnFinder,
          matching: find.byType(Ink),
        );
        expect(inkFinder, findsOneWidget);
        final Ink ink = tester.widget<Ink>(inkFinder);
        final BoxDecoration dec = ink.decoration as BoxDecoration;
        expect(dec.gradient, isNotNull);
      },
    );

    testWidgets(
      'invokes onScanTap and onUploadTap callbacks when provided',
      (WidgetTester tester) async {
        bool scanTapped = false;
        bool uploadTapped = false;

        await tester.pumpWidget(
          createHomeScreenWrapper(
            onScanTap: () => scanTapped = true,
            onUploadTap: () => uploadTapped = true,
          ),
        );
        await tester.pumpAndSettle();

        // Tap Scan report
        await tester.tap(find.widgetWithText(ElevatedButton, 'Scan report'));
        await tester.pumpAndSettle();
        expect(scanTapped, isTrue);

        // Tap Upload PDF/image
        await tester.tap(
          find.widgetWithText(OutlinedButton, 'Upload PDF/image'),
        );
        await tester.pumpAndSettle();
        expect(uploadTapped, isTrue);
      },
    );

    testWidgets(
      'tapping header row opens Add a Record bottom sheet with all options and dismisses cleanly',
      (WidgetTester tester) async {
        await tester.pumpWidget(createHomeScreenWrapper());
        await tester.pumpAndSettle();

        // Tap on "Add a report" text/row
        await tester.tap(find.text('Add a report'));
        await tester.pumpAndSettle();

        // Verify Modal Bottom Sheet appears with title and description
        expect(find.text('Add a record'), findsOneWidget);
        expect(
          find.text(
            'Files are encrypted on this phone the moment they arrive, then read on-device. Nothing is uploaded.',
          ),
          findsOneWidget,
        );

        // Verify all 3 options exist
        expect(find.text('Scan document'), findsOneWidget);
        expect(find.text('Import PDF or image'), findsOneWidget);
        expect(find.text('Load Sample Lab Reports (Demo)'), findsOneWidget);
        expect(
          find.text('AES-256-GCM VAULT · WORKS OFFLINE'),
          findsOneWidget,
        );

        // Dismiss sheet
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();

        // Verify sheet is dismissed
        expect(find.text('Add a record'), findsNothing);
      },
    );

    test('DashedRRectPainter executes painting and shouldRepaint correctly', () {
      const painter = DashedRRectPainter(
        color: Color(0x4D6FB1FF),
        strokeWidth: 1.0,
        dashWidth: 6.0,
        dashSpace: 4.0,
        borderRadius: 22.0,
      );

      const samePainter = DashedRRectPainter(
        color: Color(0x4D6FB1FF),
        strokeWidth: 1.0,
        dashWidth: 6.0,
        dashSpace: 4.0,
        borderRadius: 22.0,
      );

      const diffPainter = DashedRRectPainter(
        color: Colors.red,
        strokeWidth: 2.0,
        dashWidth: 8.0,
        dashSpace: 5.0,
        borderRadius: 18.0,
      );

      const primaryPainter = DashedRRectPainter.primary();

      expect(painter.shouldRepaint(samePainter), isFalse);
      expect(painter.shouldRepaint(diffPainter), isTrue);
      expect(primaryPainter.gradient, isNotNull);
    });
  });
}
