# Swaiva

Source-cited personal health memory. Records stay on the phone; only de-identified facts can reach the cloud, and only with consent per purpose.

- Spec for this build: `Swaiva — Technical spec for the 2-day build.pdf`
- Plan and progress: [docs/BUILD_PLAN.md](docs/BUILD_PLAN.md)
- Technical decisions: [docs/DECISIONS.md](docs/DECISIONS.md)
- Conventions for contributors and AI sessions: [CLAUDE.md](CLAUDE.md)

> **Fictional data only.** Until the Gemini API data-use terms for the chosen tier are confirmed, do not put real reports through the app.

## What this build adds

- **Two profiles**: you and one parent, separate timelines, switcher on Home.
- **Two AI paths**: Gemma 4 E2B on flagship phones, Gemini (Firebase AI Logic) on others. Same facts, prompt, citations and checks on both.
- **Consent per purpose** (read a report, explain results, visit brief) with a one-screen notice; the parent agrees on their own profile. Privacy Center shows the switches and a log of every cloud call (counts only).
- **Visit brief PDF** shared through the share sheet, with up to 3 checked AI questions.
- **Encrypted database** (SQLite3MultipleCiphers) and scrubbed full-text search.

Records never leave the phone. The cloud receives only a purpose, the de-identified question and facts (test, value, unit, printed range, "N months ago").

## Demo

On first launch choose **Explore with sample reports** (or use the empty timeline's sample button). This seeds fictional reports for you and a parent "Amma", whose fasting glucose goes 95 → 104 → 110. Switch profiles on Home and ask e.g. "What was my last fasting glucose?" or "Did any report mention fatty liver?".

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
   - `gemini_model` (string, default `gemini-3.8-flash`)
   - `cloud_enabled` (boolean, default `true`). Set to `false` to stop all cloud calls without a release.

For the cloud writer, only Firebase AI Logic, App Check and Remote Config are used. The pairing demo (below) adds anonymous Authentication, Firestore and Cloud Messaging, imported only in `lib/features/family/data/`. Realtime Database, Storage, Analytics and Crashlytics are not used; `test/unit/architecture/firebase_boundary_test.dart` enforces both rules.

## Pairing and family alerts (demo)

Two phones pair by a one-time QR code; when the owner saves a reviewed report with a result outside its printed range, the paired phone gets a push ("You have a new family update.") and an inbox entry such as "Amma's new report: fasting glucose above the lab's printed range." Alerts show which test is outside its printed range, never the value. Demo data only: alerts are stored in Firestore as plain text until the paired phone reads them.

1. Backend, once per project (Blaze plan, logged-in `firebase` and `gcloud`, Node.js 22):

   ```bash
   setup/setup.sh <project-id>
   ```

   It enables the APIs, creates Firestore in `asia-south1`, turns on TTL for invites and alerts, enables anonymous sign-in, and deploys `setup/firestore.rules`, the inbox index and two Cloud Functions. Safe to re-run.
2. Remote Config: add Boolean `pairing_enabled` and `alerts_enabled` (both default `false`), set them to `true`, publish.
3. On both phones: Home › Family. Phone A: **Show my code**; phone B: **Scan a code**. Each names the other (kept on the phone only).
4. Phone A: switch on **Share alerts**, then **Save the demo report (110 mg/dL)** and save it from the review screen. Phone B gets the push; opening the app moves the alert into its inbox and deletes it from Firestore.
5. **Unpair** on either phone clears both.

### App Check debug token (debug builds)

Debug builds use the App Check **debug provider**.

- **Option A (SDK-generated):** run a debug build once and look in logcat for a line like `Enter this debug secret into the allow list in the Firebase Console for your project: <token>`. In the Firebase console go to App Check → Apps → your Android app → ⋮ → **Manage debug tokens**, and add it.
- **Option B (fixed token):** create a token in the console under **Manage debug tokens**, then pass it at build time, never in source:

```bash
flutter run --dart-define=APP_CHECK_DEBUG_TOKEN=<your-debug-token>
```

Debug tokens are secrets: do not commit them, paste them in issues, or put them in `launch.json` files that are checked in. Release builds always use Play Integrity and ignore this define.

## Model file (flagship on-device path)

Flagship phones run **Gemma 4 E2B** (`gemma-4-E2B-it.litertlm`, 2.59 GB) on the phone through `flutter_edge_ai` + `flutter_edge_ai_litertlm`.

- Source: Hugging Face `litert-community/gemma-4-E2B-it-litert-lm` (public, not gated). It holds model weights only, never user data.
- The app downloads it on request (Privacy Center → on-device AI) into app-support storage, then checks the pinned SHA-256 (`lib/core/ai/writer/gemma_model_file.dart`) and deletes it on mismatch.
- To sideload on a test phone instead of downloading, use "Import .litertlm file" in the same screen. The file is hashed the same way.

## Running the two AI paths

The writer is picked at runtime (`lib/core/ai/writer/writer_selector.dart`):

| Phone | Writer | Needs |
|---|---|---|
| Flagship: Android 11+ (SDK 30), arm64-v8a, ≥ 7 GiB reported RAM (8 GB class), model file verified | `OnDeviceWriter` (Gemma) | the model file |
| Everything else, or Gemma failed to load/run | `CloudWriter` (Gemini via `CloudGateway`) | Firebase config + consent for the purpose |

Force a path for testing (debug or release):

```bash
flutter run --dart-define=SWAIVA_AI_PATH=cloud
```

```bash
flutter run --dart-define=SWAIVA_AI_PATH=ondevice
```

Without a build override, the user picks in **Privacy Center › Answers written by**: Automatic (the table above), On this phone (Gemma) or Google AI (Gemini, after the "Explain results" notice). Answers stream sentence by sentence; each sentence is checked before it appears. Questions that match none of the reports get a labelled general answer ("General information, not from your reports.") written from the question alone (D-031).

`ondevice` still falls back to cloud if the model is missing or fails to load. If the cloud path is blocked (no consent, kill switch, not configured, payload refused by the guard) the app shows the template answer built from the facts.

**Checking payloads:** debug builds print every cloud payload to logcat under the `[CloudGateway]` tag (`adb logcat | grep CloudGateway`). Release builds contain no payload logging.

Release build (arm64 only, as on-device needs arm64):

```bash
flutter build apk --release --target-platform android-arm64
```
