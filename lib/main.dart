import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/cloud/cloud_config.dart';
import 'core/database/app_database.dart';
import 'core/firebase/firebase_bootstrap.dart';
import 'core/firebase/firebase_providers.dart';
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

  // Cloud path setup. Failure here only disables the cloud writer; records,
  // OCR, extraction, trends and the on-device writer never depend on it.
  final firebase = await FirebaseBootstrap().run();
  final CloudConfigSource cloudConfig = firebase.isReady
      ? await RemoteCloudConfigSource.create()
      : const StaticCloudConfigSource();
  debugPrint('[Cloud] ${firebase.availability.name} ${firebase.reason ?? ''}');

  final hasCompletedOnboarding =
      database.getSetting('has_completed_onboarding') == 'true';
  final initialRoute = hasCompletedOnboarding ? '/timeline' : '/onboarding';

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        cloudAvailabilityProvider.overrideWithValue(firebase),
        cloudConfigSourceProvider.overrideWithValue(cloudConfig),
      ],
      child: SwaivaApp(initialLocation: initialRoute),
    ),
  );
}
