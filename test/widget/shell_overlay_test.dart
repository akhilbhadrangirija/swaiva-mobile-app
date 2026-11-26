import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';

import '../helpers/shell_harness.dart';

/// The shell draws its nav and add button over the tab navigators (D-052),
/// so sheets opened from a tab must go on the root navigator or their
/// bottom buttons sit under the nav and cannot be tapped.
void main() {
  testWidgets('showSwSheet from a tab: the bottom button is tappable', (
    tester,
  ) async {
    final db = AppDatabase.openInMemory();
    addTearDown(db.dispose);
    var tapped = 0;
    await tester.pumpWidget(
      shellHarness(
        overrides: [databaseProvider.overrideWithValue(db)],
        tab: (context) => Center(
          child: ElevatedButton(
            onPressed: () => showSwSheet<void>(
              context,
              (ctx) => SwSheet(
                title: 'Sheet',
                children: [
                  const SizedBox(height: 200),
                  SwButton(
                    'Done',
                    key: const ValueKey('sheet-done'),
                    onPressed: () => tapped++,
                  ),
                ],
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final done = find.byKey(const ValueKey('sheet-done'));
    expect(isHittable(tester, done), isTrue);
    await tester.tap(done);
    expect(tapped, 1);
  });
}
