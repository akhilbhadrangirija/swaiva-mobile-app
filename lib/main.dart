import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/database/app_database.dart';
import 'features/vault/presentation/vault_providers.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppDatabase database;
  try {
    database = await AppDatabase.open();
  } catch (e, stack) {
    debugPrint('Database initialization fallback to in-memory: $e\n$stack');
    database = AppDatabase.openInMemory();
  }

  final hasCompletedOnboarding =
      database.getSetting('has_completed_onboarding') == 'true';
  final initialRoute = hasCompletedOnboarding ? '/timeline' : '/onboarding';

  runApp(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(database)],
      child: SwaivaApp(initialLocation: initialRoute),
    ),
  );
}
