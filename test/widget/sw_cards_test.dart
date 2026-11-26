import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/theme/app_theme.dart';
import 'package:swaiva_app/shared/widgets/sw_cards.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';

void main() {
  final themes = {'light': AppTheme.lightTheme, 'dark': AppTheme.darkTheme};

  for (final entry in themes.entries) {
    group('card kit (${entry.key})', () {
      Future<void> pump(WidgetTester tester, Widget child) {
        return tester.pumpWidget(
          MaterialApp(
            theme: entry.value,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: child,
              ),
            ),
          ),
        );
      }

      testWidgets('SwActionCard shows label and badge, fires taps', (
        tester,
      ) async {
        var taps = 0;
        await pump(
          tester,
          Column(
            children: [
              SwActionCard(
                icon: Icons.add_rounded,
                label: 'Add report',
                badgeCount: 3,
                onTap: () => taps++,
              ),
              const SwActionCard(
                icon: Icons.chat_rounded,
                label: 'Ask',
                highlight: true,
              ),
              const SwActionCard(
                icon: Icons.chat_rounded,
                label: 'Picked',
                selected: true,
              ),
            ],
          ),
        );
        expect(find.text('Add report'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('Ask'), findsOneWidget);
        await tester.tap(find.text('Add report'));
        expect(taps, 1);
      });

      testWidgets('SwCardGrid lays 3 children into 2 rows', (tester) async {
        await pump(
          tester,
          const SwCardGrid(
            children: [
              SwActionCard(icon: Icons.add, label: 'One'),
              SwActionCard(icon: Icons.add, label: 'Two'),
              SwActionCard(icon: Icons.add, label: 'Three'),
            ],
          ),
        );
        expect(
          find.descendant(
            of: find.byType(SwCardGrid),
            matching: find.byType(IntrinsicHeight),
          ),
          findsNWidgets(2),
        );
        // Labels are centred in their tiles (D-052), so compare centres.
        final one = tester.getCenter(find.text('One'));
        final two = tester.getCenter(find.text('Two'));
        final three = tester.getCenter(find.text('Three'));
        expect(two.dx, greaterThan(one.dx));
        expect(three.dy, greaterThan(one.dy));
        expect(three.dx, one.dx);
      });

      testWidgets('SwStatCard shows value and label, taps', (tester) async {
        var taps = 0;
        await pump(
          tester,
          Column(
            children: [
              SwStatCard(
                value: '12',
                label: 'reports',
                icon: Icons.description_outlined,
                onTap: () => taps++,
              ),
              for (final t in SwTone.values)
                SwStatCard(value: '${t.index}', label: t.name, tone: t),
            ],
          ),
        );
        expect(find.text('12'), findsOneWidget);
        expect(find.text('reports'), findsOneWidget);
        expect(find.text('high'), findsOneWidget);
        await tester.tap(find.text('reports'));
        expect(taps, 1);
      });

      testWidgets('SwListCard shows title, meta, dot; taps', (tester) async {
        var taps = 0;
        await pump(
          tester,
          Column(
            children: [
              SwListCard(
                icon: Icons.science_outlined,
                title: 'Blood panel',
                meta: '3 days ago',
                unread: true,
                showChevron: true,
                trailing: const SwStatusChip('High', tone: SwTone.high),
                onTap: () => taps++,
              ),
              const SwListCard(title: 'Plain'),
            ],
          ),
        );
        expect(find.text('Blood panel'), findsOneWidget);
        expect(find.text('3 days ago'), findsOneWidget);
        expect(find.text('High'), findsOneWidget);
        expect(find.byKey(const ValueKey('sw-unread-dot')), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
        await tester.tap(find.text('Blood panel'));
        expect(taps, 1);
      });

      testWidgets('SwToggleCard: switch key and card body both toggle', (
        tester,
      ) async {
        final seen = <bool>[];
        await pump(
          tester,
          SwToggleCard(
            icon: Icons.cloud_outlined,
            title: 'Gemini',
            value: false,
            switchKey: const ValueKey('consent-switch-x'),
            onChanged: seen.add,
          ),
        );
        expect(find.byKey(const ValueKey('consent-switch-x')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('consent-switch-x')));
        expect(seen, [true]);
        await tester.tap(find.text('Gemini'));
        expect(seen, [true, true]);
      });

      testWidgets('SwInfoButton fires; showSwInfo opens and closes', (
        tester,
      ) async {
        await pump(
          tester,
          Builder(
            builder: (context) => SwInfoButton(
              onTap: () => showSwInfo(
                context,
                title: 'About this',
                points: const [
                  SwInfoPoint(icon: Icons.lock_outline, text: 'Stays here'),
                  SwInfoPoint(icon: Icons.cloud_off, text: 'Never sent'),
                ],
                footer: const Text('Footer line'),
              ),
            ),
          ),
        );
        await tester.tap(find.byTooltip('More info'));
        await tester.pumpAndSettle();
        expect(find.text('About this'), findsOneWidget);
        expect(find.text('Stays here'), findsOneWidget);
        expect(find.text('Never sent'), findsOneWidget);
        expect(find.text('Footer line'), findsOneWidget);
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();
        expect(find.text('About this'), findsNothing);
      });

      testWidgets('SwStatusChip renders label and icon', (tester) async {
        await pump(
          tester,
          Column(
            children: [
              for (final t in SwTone.values)
                SwStatusChip('Chip ${t.name}', icon: Icons.circle, tone: t),
            ],
          ),
        );
        expect(find.text('Chip ok'), findsOneWidget);
        expect(find.byIcon(Icons.circle), findsNWidgets(SwTone.values.length));
      });

      testWidgets('EmptyState with and without icon and body', (tester) async {
        await pump(
          tester,
          const Column(
            children: [
              EmptyState(title: 'Old style', body: 'Body text'),
              EmptyState(title: 'Only title', icon: Icons.inbox_outlined),
            ],
          ),
        );
        expect(find.text('Old style'), findsOneWidget);
        expect(find.text('Body text'), findsOneWidget);
        expect(find.text('Only title'), findsOneWidget);
        expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
        expect(find.byType(IconChip), findsOneWidget);
      });
    });
  }
}
