import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/family/data/family_backend.dart';
import 'package:swaiva_app/features/family/data/family_local_store.dart';
import 'package:swaiva_app/features/family/domain/family_alert.dart';
import 'package:swaiva_app/features/records/presentation/records_screen.dart';
import 'package:swaiva_app/features/records/presentation/widgets/profile_card.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.openInMemory());
  tearDown(() => db.dispose());

  Widget host(Widget child) => ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp(home: Scaffold(body: child)),
  );

  void pair() {
    final store = FamilyLocalStore(db)
      ..savePair(pairId: 'p1', peerUid: 'u', role: PairRole.joiner)
      ..setPeerName('Amma');
    store.saveToInbox(
      const RemoteAlert(
        id: 'a1',
        from: 'u',
        pairId: 'p1',
        content: FamilyAlertContent(
          reportLabel: 'lab report',
          relativeDate: 'today',
          items: [AlertItem('HbA1c', AlertDirection.above)],
        ),
      ),
    );
  }

  testWidgets('owner card falls back to "You" and counts from the DB', (
    tester,
  ) async {
    await tester.pumpWidget(host(const OwnerProfileCard(showDetails: true)));
    await tester.pumpAndSettle();
    expect(find.text('You'), findsOneWidget);
    expect(find.text('You · This phone'), findsOneWidget);
    expect(find.text('00'), findsNWidgets(3));
    expect(find.textContaining('No records yet'), findsOneWidget);
    expect(find.text('View Details'), findsOneWidget);
  });

  testWidgets('owner card uses the stored profile name', (tester) async {
    db.setSetting('user_profile_name', 'Meera');
    await tester.pumpWidget(host(const OwnerProfileCard()));
    await tester.pumpAndSettle();
    expect(find.text('Meera'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('View Details'), findsNothing);
  });

  testWidgets('paired card shows the local name and alert counts', (
    tester,
  ) async {
    pair();
    await tester.pumpWidget(host(const PairedProfileCard(showDetails: true)));
    await tester.pumpAndSettle();
    expect(find.text('Amma'), findsOneWidget);
    expect(find.text('Paired phone'), findsOneWidget);
    expect(find.textContaining('LAST ALERT'), findsOneWidget);
    expect(find.text('01'), findsNWidgets(3));
  });

  testWidgets('Records: not paired invites pairing', (tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(const RecordsScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('records-add')), findsOneWidget);
    expect(find.text('Pair a family phone'), findsOneWidget);
    expect(find.byKey(const ValueKey('records-family-note')), findsNothing);
    expect(find.text('No records yet'), findsWidgets);
  });

  testWidgets('Records: paired shows the card and the footnote', (
    tester,
  ) async {
    pair();
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(const RecordsScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paired-profile-card')), findsOneWidget);
    expect(find.text('Pair a family phone'), findsNothing);
    expect(
      find.textContaining('Amma keeps their records on their own phone'),
      findsOneWidget,
    );
  });
}
