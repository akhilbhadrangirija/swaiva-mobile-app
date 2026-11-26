import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/core/firebase/firebase_bootstrap.dart';
import 'package:swaiva_app/core/firebase/firebase_providers.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/consent/domain/purpose_copy.dart';
import 'package:swaiva_app/features/family/data/family_backend.dart';
import 'package:swaiva_app/features/family/data/family_local_store.dart';
import 'package:swaiva_app/features/family/domain/family_alert.dart';
import 'package:swaiva_app/features/family/presentation/family_providers.dart';
import 'package:swaiva_app/features/family/presentation/family_screen.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';
import 'package:swaiva_app/shared/widgets/sw_components.dart';

import '../helpers/family_fakes.dart';

void main() {
  late AppDatabase db;
  late FakeFamilyCloud cloud;
  setUp(() {
    db = AppDatabase.openInMemory();
    cloud = FakeFamilyCloud();
  });
  tearDown(() => db.dispose());

  Widget app({bool ready = true, bool pairing = true}) => ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      biomarkerDictionaryProvider.overrideWith(
        (ref) => Future.value(BiomarkerDictionary(const [])),
      ),
      cloudAvailabilityProvider.overrideWithValue(
        ready
            ? const FirebaseBootstrapResult(CloudAvailability.ready)
            : FirebaseBootstrapResult.notConfigured,
      ),
      cloudConfigSourceProvider.overrideWithValue(
        StaticCloudConfigSource(
          CloudConfig(pairingEnabled: pairing, alertsEnabled: pairing),
        ),
      ),
      familyBackendProvider.overrideWithValue(
        ready ? FakeFamilyBackend(cloud, 'uid-B') : null,
      ),
      familyPushProvider.overrideWithValue(null),
    ],
    child: const MaterialApp(home: FamilyScreen()),
  );

  String allText(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
      .join('\n');

  void pairHere() {
    cloud.pairs['p1'] = const RemotePair(
      id: 'p1',
      inviter: 'uid-A',
      joiner: 'uid-B',
    );
    final store = FamilyLocalStore(db)
      ..savePair(pairId: 'p1', peerUid: 'uid-A', role: PairRole.joiner);
    store.setPeerName('Amma');
  }

  testWidgets('without Firebase: says so; wording rules hold', (tester) async {
    await tester.pumpWidget(app(ready: false));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('family-unavailable')), findsOneWidget);
    expect(find.text(FamilyScreen.notEmergency), findsOneWidget);
    await tester.tap(find.byTooltip('About family alerts'));
    await tester.pumpAndSettle();
    expect(find.text(PurposeCopy.alertsLine), findsOneWidget);
    expect(allText(tester).toLowerCase(), isNot(contains('encrypt')));
  });

  testWidgets('pairing switched off in Remote Config', (tester) async {
    await tester.pumpWidget(app(pairing: false));
    await tester.pumpAndSettle();
    expect(find.textContaining('Switched off'), findsOneWidget);
    expect(find.byKey(const ValueKey('family-invite')), findsNothing);
  });

  testWidgets('not paired: show a code or scan one', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('family-invite')), findsOneWidget);
    expect(find.byKey(const ValueKey('family-scan')), findsOneWidget);
  });

  testWidgets('paired: name, Share alerts off by default, inbox wording', (
    tester,
  ) async {
    pairHere();
    cloud.alerts['a1'] = {
      'from': 'uid-A',
      'to': 'uid-B',
      'pairId': 'p1',
      'reportLabel': 'lab report',
      'relativeDate': 'today',
      'items': [
        const AlertItem('Fasting Glucose', AlertDirection.above).toMap(),
      ],
    };
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Paired with Amma'), findsOneWidget);
    final sw = tester.widget<SwToggle>(
      find.byKey(const ValueKey('share-alerts-switch')),
    );
    expect(sw.value, isFalse);
    expect(
      find.text(
        "Amma's new report: fasting glucose above the lab's printed range.",
      ),
      findsOneWidget,
    );
    expect(cloud.alerts, isEmpty, reason: 'deleted from Firebase once saved');
    expect(allText(tester).toLowerCase(), isNot(contains('encrypt')));
  });

  testWidgets('turning Share alerts on shows the notice; agreeing records it', (
    tester,
  ) async {
    pairHere();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('share-alerts-switch')));
    await tester.pumpAndSettle();
    expect(find.text('Share alerts with your family member'), findsOneWidget);
    expect(find.textContaining('test values'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('consent-agree')));
    await tester.tap(find.byKey(const ValueKey('consent-agree')));
    await tester.pumpAndSettle();
    expect(
      db
          .getLatestConsent(profileId: 1, purpose: ConsentPurpose.shareAlerts)!
          .granted,
      isTrue,
    );
    expect(
      tester
          .widget<SwToggle>(find.byKey(const ValueKey('share-alerts-switch')))
          .value,
      isTrue,
    );
  });

  testWidgets('the other phone unpairing clears this one', (tester) async {
    pairHere();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Paired with Amma'), findsOneWidget);

    await FakeFamilyBackend(cloud, 'uid-A').deletePair('p1');
    await tester.pumpAndSettle();
    expect(find.text('Paired with Amma'), findsNothing);
    expect(find.byKey(const ValueKey('family-invite')), findsOneWidget);
    expect(FamilyLocalStore(db).pair(), isNull);
  });
}
