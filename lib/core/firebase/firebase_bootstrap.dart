import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Whether the cloud writer path (Gemini via Firebase AI Logic) can be used.
///
/// The app must keep working when Firebase is not configured: records never
/// depend on the cloud, so a missing `google-services.json` only disables the
/// cloud writer.
enum CloudAvailability {
  /// Firebase initialised and App Check activated.
  ready,

  /// No Firebase config in this build (e.g. a fresh clone, tests).
  notConfigured,

  /// Firebase config exists but initialisation or App Check failed.
  failed,
}

@immutable
class FirebaseBootstrapResult {
  final CloudAvailability availability;

  /// Short technical reason for logs and the Privacy Center. Never holds
  /// user data.
  final String? reason;

  const FirebaseBootstrapResult(this.availability, [this.reason]);

  bool get isReady => availability == CloudAvailability.ready;

  static const notConfigured = FirebaseBootstrapResult(
    CloudAvailability.notConfigured,
    'Firebase is not configured in this build',
  );
}

typedef FirebaseInitializer = Future<void> Function();
typedef AppCheckActivator = Future<void> Function(
  AndroidAppCheckProvider provider,
);

/// Debug token for App Check, passed at build time with
/// `--dart-define=APP_CHECK_DEBUG_TOKEN=...`. Never committed. When empty, the
/// Android SDK generates a token and prints it to logcat on first run so it
/// can be registered in the Firebase console (see README).
const String kAppCheckDebugToken = String.fromEnvironment(
  'APP_CHECK_DEBUG_TOKEN',
);

/// Initialises Firebase core and App Check.
///
/// Only Firebase AI Logic (via `CloudGateway`), App Check and Remote Config
/// are used. Nothing that stores or transmits health data.
class FirebaseBootstrap {
  final FirebaseInitializer _initializeApp;
  final AppCheckActivator _activateAppCheck;
  final bool _isDebug;
  final String _debugToken;

  FirebaseBootstrap({
    FirebaseInitializer? initializeApp,
    AppCheckActivator? activateAppCheck,
    bool isDebug = kDebugMode,
    String debugToken = kAppCheckDebugToken,
  }) : _initializeApp = initializeApp ?? _defaultInitializeApp,
       _activateAppCheck = activateAppCheck ?? _defaultActivateAppCheck,
       _isDebug = isDebug, // ignore: prefer_initializing_formals
       _debugToken = debugToken; // ignore: prefer_initializing_formals

  /// App Check provider for this build: the debug provider in debug builds,
  /// Play Integrity in release builds.
  AndroidAppCheckProvider get androidProvider {
    if (_isDebug) {
      return AndroidDebugProvider(
        debugToken: _debugToken.isEmpty ? null : _debugToken,
      );
    }
    return const AndroidPlayIntegrityProvider();
  }

  Future<FirebaseBootstrapResult> run() async {
    try {
      await _initializeApp();
    } on FirebaseException catch (e) {
      // Android reports missing google-services values as `no-app` /
      // `not-initialized`; treat every core init failure as "not configured"
      // so the app stays fully usable offline.
      return FirebaseBootstrapResult(
        CloudAvailability.notConfigured,
        'Firebase init: ${e.code}',
      );
    } catch (e) {
      return FirebaseBootstrapResult(
        CloudAvailability.notConfigured,
        'Firebase init: ${e.runtimeType}',
      );
    }

    try {
      await _activateAppCheck(androidProvider);
    } catch (e) {
      // AI Logic enforces App Check, so without it cloud calls would fail.
      return FirebaseBootstrapResult(
        CloudAvailability.failed,
        'App Check: ${e.runtimeType}',
      );
    }

    return const FirebaseBootstrapResult(CloudAvailability.ready);
  }

  static Future<void> _defaultInitializeApp() async {
    await Firebase.initializeApp();
  }

  static Future<void> _defaultActivateAppCheck(
    AndroidAppCheckProvider provider,
  ) {
    return FirebaseAppCheck.instance.activate(providerAndroid: provider);
  }
}
