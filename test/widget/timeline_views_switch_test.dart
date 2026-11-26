import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/app.dart';
import 'package:swaiva_app/app/theme/swaiva_colors.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  testWidgets('Timeline views switch keeps the Timeline nav item selected', (
    tester,
  ) async {
    final db = AppDatabase.openInMemory();
    addTearDown(db.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const SwaivaApp(),
      ),
    );
    await tester.pumpAndSettle();

    Color? navColor(String tab) =>
        (tester
                    .widget<AnimatedContainer>(
                      find.descendant(
                        of: find.byKey(Key('nav-$tab')),
                        matching: find.byType(AnimatedContainer),
                      ),
                    )
                    .decoration!
                as BoxDecoration)
            .color;

    await tester.tap(find.byKey(const Key('nav-timeline')));
    await tester.pumpAndSettle();
    expect(find.text('No records yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('timeline-view-timeline')), findsOne);

    await tester.tap(find.byKey(const ValueKey('timeline-view-trends')));
    await tester.pumpAndSettle();
    expect(find.text('No trends yet'), findsOneWidget);
    expect(find.text('No records yet'), findsNothing);
    expect(navColor('timeline'), SwaivaColors.light.navActiveBg);
    expect(navColor('home'), Colors.transparent);

    await tester.tap(find.byKey(const ValueKey('timeline-view-timeline')));
    await tester.pumpAndSettle();
    expect(find.text('No records yet'), findsOneWidget);
    expect(navColor('timeline'), SwaivaColors.light.navActiveBg);
  });
}
