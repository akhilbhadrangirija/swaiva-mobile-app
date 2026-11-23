# Swaiva

Source-cited personal health memory. Records stay on the phone; only de-identified facts can reach the cloud, and only with consent per purpose.

- Spec for this build: `Swaiva — Technical spec for the 2-day build.pdf`
- Plan and progress: [docs/BUILD_PLAN.md](docs/BUILD_PLAN.md)
- Technical decisions: [docs/DECISIONS.md](docs/DECISIONS.md)
- Conventions for contributors and AI sessions: [CLAUDE.md](CLAUDE.md)

> **Fictional data only.** Until the Gemini API data-use terms for the chosen tier are confirmed, do not put real reports through the app.

## Requirements

- Flutter 3.47+ / Dart 3.13+
- Android Studio / Android SDK (compileSdk 37). Android first; iOS is not configured for this build.

```bash
flutter pub get
```

```bash
flutter test
```

```bash
flutter analyze
```

## Firebase setup (cloud writer path)

The app builds and runs **without** Firebase: the cloud path then reports "not configured" and answers come from the on-device writer or the template answer. To enable the cloud path:

1. Create a Firebase project and add an Android app with package name `com.swaiva.swaiva_app`.
2. In the console, enable **Firebase AI Logic** and choose the Gemini API provider (Developer API or the paid Agent Platform / Vertex AI API). Read that tier's data-use terms before any real data (see spec, "Check before real data").
3. Download `google-services.json` to `android/app/google-services.json`. **This file is git-ignored; never commit it.** The Gradle build applies the google-services plugin only when the file exists.
4. Enable **App Check** with the **Play Integrity** provider for release builds. Firebase AI Logic enforces App Check.
5. Optional: **Remote Config** parameters
   - `gemini_model` (string, default `gemini-2.5-flash`)
   - `cloud_enabled` (boolean, default `true`). Set to `false` to stop all cloud calls without a release.

Only Firebase AI Logic, App Check and Remote Config are used. Firestore, Realtime Database, Storage for user data, Authentication, Analytics, Crashlytics and Cloud Messaging are not used; `test/unit/architecture/firebase_boundary_test.dart` fails if any of them is imported. (`firebase_auth` is pulled in transitively by `firebase_ai`; the app never calls it.)

### App Check debug token (debug builds)

Debug builds use the App Check **debug provider**.

- **Option A (SDK-generated):** run a debug build once and look in logcat for a line like `Enter this debug secret into the allow list in the Firebase Console for your project: <token>`. In the Firebase console go to App Check → Apps → your Android app → ⋮ → **Manage debug tokens**, and add it.
- **Option B (fixed token):** create a token in the console under **Manage debug tokens**, then pass it at build time, never in source:

```bash
flutter run --dart-define=APP_CHECK_DEBUG_TOKEN=<your-debug-token>
```

Debug tokens are secrets: do not commit them, paste them in issues, or put them in `launch.json` files that are checked in. Release builds always use Play Integrity and ignore this define.

## Model file (flagship on-device path)

_Filled in by milestone 4 (Gemma 4 E2B `.litertlm` download, SHA-256 check, device check)._

## Running the two AI paths

_Filled in by milestone 4 (flagship vs everyday phone, forcing a path for testing)._
