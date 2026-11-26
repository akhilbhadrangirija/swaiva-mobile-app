import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/cloud/cloud_config.dart';
import 'core/database/app_database.dart';
import 'core/firebase/firebase_bootstrap.dart';
import 'core/firebase/firebase_providers.dart';
import 'core/security/encrypted_vault.dart';
import 'core/security/keystore_provider.dart';
import 'core/security/vault_orphans.dart';
import 'features/vault/presentation/vault_providers.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicenses();

  AppDatabase database;
  try {
    database = await AppDatabase.open();
  } catch (e, stack) {
    debugPrint('Database initialization fallback to in-memory: $e\n$stack');
    database = AppDatabase.openInMemory();
  }

  // Files of rows a migration removed (v4: the former second profile).
  unawaited(
    VaultOrphans.sweep(
      database,
      EncryptedVault(keystoreProvider: KeystoreProvider()),
    ).catchError((Object _) => 0),
  );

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

/// The bundled fonts are OFL (D-052); their licences show on the licence page.
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (family, path) in const [
      ('Swaiva Sans (Google Sans Flex)', 'assets/fonts/OFL-SwaivaSans.txt'),
      ('Swaiva Display (Space Grotesk)', 'assets/fonts/OFL-SwaivaDisplay.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString(path));
    }
  });
}
