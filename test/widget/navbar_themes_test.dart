import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/app.dart';
import 'package:swaiva_app/app/theme/swaiva_colors.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

/// D-040, D-052: the icon nav and the add button have one layout in both
/// themes; only the colours differ.
void main() {
  Future<Map<String, Rect>> layout(
    WidgetTester tester,
    String appearance,
    String tab,
  ) async {
    final db = AppDatabase.openInMemory()..setSetting('appearance', appearance);
    addTearDown(db.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const SwaivaApp(),
      ),
    );
    await tester.pumpAndSettle();
    final item = find.byKey(Key('nav-$tab'));
    await tester.tap(item);
    await tester.pumpAndSettle();

    final add = find.byKey(const Key('shell-add'));
    final square = find.descendant(
      of: item,
      matching: find.byType(AnimatedContainer),
    );
    final c = tester.element(square).sw;
    expect(
      Theme.of(tester.element(square)).brightness,
      appearance == 'dark' ? Brightness.dark : Brightness.light,
    );
    final deco =
        tester.widget<AnimatedContainer>(square).decoration! as BoxDecoration;
    expect(deco.color, c.navActiveBg, reason: '$appearance $tab active');
    final icon = tester.widget<Icon>(
      find.descendant(of: square, matching: find.byType(Icon)),
    );
    expect(icon.color, c.navActiveFg);
    expect(icon.size, 24);
    return {
      'add': tester.getRect(add),
      'nav': tester.getRect(find.byKey(const Key('shell-nav'))),
      'square': tester.getRect(square),
    };
  }

  for (final tab in ['home', 'timeline', 'records', 'you']) {
    testWidgets('$tab: same nav and add button in light and dark', (
      tester,
    ) async {
      final light = await layout(tester, 'light', tab);
      final dark = await layout(tester, 'dark', tab);
      expect(dark, light);
      expect(light['square']!.size, const Size(48, 48));
      expect(light['add']!.size, const Size(56, 56));
      expect(light['nav']!.height, 72);
      // The add button floats above the nav, at its right end.
      expect(light['add']!.bottom, lessThan(light['nav']!.top));
      expect(light['add']!.right, closeTo(light['nav']!.right - 4, 0.5));
    });
  }
}
