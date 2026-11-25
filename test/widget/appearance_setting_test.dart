import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/theme/app_theme.dart';
import 'package:swaiva_app/app/theme/appearance.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/privacy_firewall/presentation/privacy_vault_center_screen.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.openInMemory());
  tearDown(() => db.dispose());

  /// The app's MaterialApp wiring (themeMode from [appearanceProvider]).
  Widget app() => ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ref.watch(appearanceProvider).mode,
        home: const Scaffold(body: AppearanceSetting()),
      ),
    ),
  );

  Brightness brightness(WidgetTester tester) => Theme.of(
    tester.element(find.byType(AppearanceSetting)),
  ).brightness;

  testWidgets('three options; Light and Dark switch the app theme', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    for (final k in ['system', 'light', 'dark']) {
      expect(find.byKey(ValueKey('appearance-$k')), findsOneWidget);
    }
    // System follows the (dark) phone.
    expect(brightness(tester), Brightness.dark);

    await tester.tap(find.byKey(const ValueKey('appearance-light')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppearanceSetting)),
    );
    expect(container.read(appearanceProvider), Appearance.light);
    expect(brightness(tester), Brightness.light);
    expect(AppearanceStore(db).read(), Appearance.light);

    await tester.tap(find.byKey(const ValueKey('appearance-dark')));
    await tester.pumpAndSettle();
    expect(container.read(appearanceProvider), Appearance.dark);
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('pills are at least 44px tall', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final size = tester.getSize(find.byKey(const ValueKey('appearance-light')));
    expect(size.height, greaterThanOrEqualTo(44));
  });
}
