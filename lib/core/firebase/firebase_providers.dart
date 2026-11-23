import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cloud/cloud_config.dart';
import 'firebase_bootstrap.dart';

/// Result of [FirebaseBootstrap.run], overridden in `main`. Defaults to
/// "not configured" so tests and offline builds never touch the cloud.
final cloudAvailabilityProvider = Provider<FirebaseBootstrapResult>(
  (ref) => FirebaseBootstrapResult.notConfigured,
);

/// Cloud settings source (Remote Config when Firebase is ready), overridden in
/// `main`. Read `.current` at call time.
final cloudConfigSourceProvider = Provider<CloudConfigSource>(
  (ref) => const StaticCloudConfigSource(),
);
