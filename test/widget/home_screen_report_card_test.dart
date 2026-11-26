import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/home/presentation/home_screen.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/dashed_rrect_painter.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';
import 'package:swaiva_app/shared/widgets/sw_cards.dart';

void main() {
  group('HomeScreen "Add a report" tile', () {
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
            body: HomeScreen(onScanTap: onScanTap, onUploadTap: onUploadTap),
          ),
        ),
      );
    }

    Future<void> openSheet(WidgetTester tester) async {
      final tile = find.byKey(const ValueKey('home-add-report'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }

    testWidgets('shows the tile titled "Add a report"', (tester) async {
      await tester.pumpWidget(createHomeScreenWrapper());
      await tester.pumpAndSettle();

      final tile = find.byKey(const ValueKey('home-add-report'));
      expect(tile, findsOneWidget);
      expect(
        find.descendant(of: tile, matching: find.text('Add a report')),
        findsOneWidget,
      );
      // No inline scan/upload buttons on Home any more: the sheet has them.
      expect(find.text('Scan report'), findsNothing);
      expect(find.text('Upload file'), findsNothing);
    });

    testWidgets('tapping the tile opens the sheet with scan and upload', (
      tester,
    ) async {
      await tester.pumpWidget(createHomeScreenWrapper());
      await tester.pumpAndSettle();

      await openSheet(tester);

      expect(find.byType(SwSheet), findsOneWidget);
      expect(find.text('Add a record'), findsOneWidget);
      expect(find.widgetWithText(SwActionCard, 'Scan report'), findsOneWidget);
      expect(find.widgetWithText(SwActionCard, 'Upload file'), findsOneWidget);
      expect(find.widgetWithText(SwActionCard, 'Samples'), findsOneWidget);

      // Dismiss the sheet.
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('Add a record'), findsNothing);
    });

    testWidgets('choosing scan in the sheet calls onScanTap', (tester) async {
      var scanTapped = false;
      var uploadTapped = false;
      await tester.pumpWidget(
        createHomeScreenWrapper(
          onScanTap: () => scanTapped = true,
          onUploadTap: () => uploadTapped = true,
        ),
      );
      await tester.pumpAndSettle();

      await openSheet(tester);
      await tester.tap(find.text('Scan report'));
      await tester.pumpAndSettle();

      expect(scanTapped, isTrue);
      expect(uploadTapped, isFalse);
      expect(find.text('Add a record'), findsNothing); // sheet closed
    });

    testWidgets('choosing upload in the sheet calls onUploadTap', (
      tester,
    ) async {
      var scanTapped = false;
      var uploadTapped = false;
      await tester.pumpWidget(
        createHomeScreenWrapper(
          onScanTap: () => scanTapped = true,
          onUploadTap: () => uploadTapped = true,
        ),
      );
      await tester.pumpAndSettle();

      await openSheet(tester);
      await tester.tap(find.text('Upload file'));
      await tester.pumpAndSettle();

      expect(uploadTapped, isTrue);
      expect(scanTapped, isFalse);
      expect(find.text('Add a record'), findsNothing); // sheet closed
    });

    test(
      'DashedRRectPainter executes painting and shouldRepaint correctly',
      () {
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
      },
    );
  });
}
