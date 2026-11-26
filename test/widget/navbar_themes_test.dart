import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/app.dart';
import 'package:swaiva_app/app/theme/swaiva_colors.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

/// D-040: the nav and the add button have one layout in both themes; only
/// the colours differ.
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
    await tester.tap(find.text(tab).last);
    await tester.pumpAndSettle();

    final add = find.bySemanticsLabel('Add a record');
    // The Trends page title is also "Trends"; the nav label is the one
    // inside an AnimatedContainer pill.
    final label = find.descendant(
      of: find.byType(AnimatedContainer),
      matching: find.text(tab),
    );
    final pill = find.ancestor(
      of: label,
      matching: find.byType(AnimatedContainer),
    );
    final c = tester.element(label).sw;
    expect(
      Theme.of(tester.element(label)).brightness,
      appearance == 'dark' ? Brightness.dark : Brightness.light,
    );
    final deco =
        tester.widget<AnimatedContainer>(pill).decoration! as BoxDecoration;
    expect(deco.color, c.navActiveBg, reason: '$appearance $tab active pill');
    expect(tester.widget<Text>(label).style!.fontSize, 11);
    return {
      'add': tester.getRect(add),
      'pill': tester.getRect(pill),
      'label': tester.getRect(label),
    };
  }

  for (final tab in ['Home', 'Timeline', 'Trends', 'You']) {
    testWidgets('$tab: same nav and add button in light and dark', (
      tester,
    ) async {
      final light = await layout(tester, 'light', tab);
      final dark = await layout(tester, 'dark', tab);
      expect(dark, light);
    });
  }
}
