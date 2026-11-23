import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/database/models/profile_entry.dart';
import 'package:swaiva_app/features/home/presentation/home_screen.dart';
import 'package:swaiva_app/features/profiles/data/profile_repository.dart';
import 'package:swaiva_app/features/profiles/presentation/active_profile_provider.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

DocumentEntry _doc(String id, String title) => DocumentEntry(
  id: id,
  title: title,
  docType: DocType.labReport,
  encryptedFilePath: 'vault/$id.enc',
  mimeType: 'application/pdf',
  providerName: 'Fictional Labs',
  reportDate: DateTime(2026, 10, 1).millisecondsSinceEpoch,
  importedAt: DateTime(2026, 10, 1).millisecondsSinceEpoch,
  processingStatus: ProcessingStatus.verified,
);

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.openInMemory());
  tearDown(() => db.dispose());

  group('ProfileRepository', () {
    test('active profile falls back to self when unset or unknown', () {
      final repo = ProfileRepository(db);
      expect(repo.loadActiveProfileId(), ProfileIds.self);
      db.setSetting(ProfileRepository.activeProfileKey, '2');
      expect(repo.loadActiveProfileId(), ProfileIds.self,
          reason: 'profile 2 does not exist');
      repo.addParent('Amma');
      expect(repo.loadActiveProfileId(), ProfileIds.parent);
      expect(() => repo.saveActiveProfileId(7), throwsArgumentError);
    });

    test('legacy user name is copied into profile 1 once; rename writes both',
        () {
      db.setSetting(ProfileRepository.legacySelfNameKey, 'Alex');
      final repo = ProfileRepository(db)..syncSelfNameFromLegacy();
      expect(db.getProfile(1)!.displayName, 'Alex');
      repo.renameSelf('Sam');
      expect(db.getProfile(1)!.displayName, 'Sam');
      expect(db.getSetting(ProfileRepository.legacySelfNameKey), 'Sam');
      db.setSetting(ProfileRepository.legacySelfNameKey, 'Other');
      repo.syncSelfNameFromLegacy();
      expect(db.getProfile(1)!.displayName, 'Sam',
          reason: 'only the default name is replaced');
    });
  });

  group('providers', () {
    test('switching profile swaps the document list', () {
      db.insertParentProfile('Amma');
      db.insertDocument(_doc('mine', 'My panel'), profileId: 1);
      db.insertDocument(_doc('theirs', 'Parent panel'), profileId: 2);
      final c = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(c.dispose);

      expect(c.read(documentListProvider).map((d) => d.id), ['mine']);
      c.read(activeProfileIdProvider.notifier).select(2);
      expect(c.read(documentListProvider).map((d) => d.id), ['theirs']);
      expect(db.getSetting(ProfileRepository.activeProfileKey), '2',
          reason: 'persisted across launches');
    });

    test('vault wipe returns to self and removes the parent', () async {
      db.insertParentProfile('Amma');
      final c = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(c.dispose);
      c.read(activeProfileIdProvider.notifier).select(2);
      db.wipeAllData();
      c.read(activeProfileIdProvider.notifier).resetToSelf();
      c.read(profilesProvider.notifier).refresh();
      expect(c.read(activeProfileIdProvider), 1);
      expect(c.read(profilesProvider).map((p) => p.id), [1]);
    });
  });

  group('Home profile switcher', () {
    Widget wrap() => ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: Scaffold(body: HomeScreen())),
    );

    testWidgets('shows You and Add a parent when there is no parent',
        (tester) async {
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('profile-chip-1')), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-parent-chip')), findsOneWidget);
    });

    testWidgets('Add a parent creates profile 2 and switches to it',
        (tester) async {
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('add-parent-chip')));
      await tester.pumpAndSettle();
      expect(find.text('Add a parent'), findsWidgets);

      // Empty name is rejected.
      await tester.tap(find.byKey(const ValueKey('add-parent-submit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Enter a name'), findsOneWidget);
      expect(db.getProfile(2), isNull);

      await tester.enterText(
          find.byKey(const ValueKey('parent-name-field')), 'Amma');
      await tester.tap(find.byKey(const ValueKey('add-parent-submit')));
      await tester.pumpAndSettle();

      final parent = db.getProfile(2)!;
      expect(parent.displayName, 'Amma');
      expect(parent.relation, ProfileRelation.parent);
      expect(find.byKey(const ValueKey('profile-chip-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-parent-chip')), findsNothing,
          reason: 'one parent at most in this build');
      final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)));
      expect(container.read(activeProfileIdProvider), 2);
    });

    testWidgets('tapping a chip switches the active profile', (tester) async {
      db.insertParentProfile('Amma');
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)));
      expect(container.read(activeProfileIdProvider), 1);
      await tester.tap(find.byKey(const ValueKey('profile-chip-2')));
      await tester.pumpAndSettle();
      expect(container.read(activeProfileIdProvider), 2);
      await tester.tap(find.byKey(const ValueKey('profile-chip-1')));
      await tester.pumpAndSettle();
      expect(container.read(activeProfileIdProvider), 1);
    });
  });
}
