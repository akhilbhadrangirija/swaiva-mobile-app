# Technical decisions (2-day build)

Choices the spec (`Swaiva — Technical spec for the 2-day build.pdf`) did not dictate. Product decisions confirmed by the owner are marked **(confirmed)**. The prototype's older ADRs are in `docs/TECHNICAL_DECISIONS.md`; where they disagree with the code (e.g. ADR-003 Drift + SQLCipher was never implemented), the code and this file win.

## D-000 Project setup (confirmed)
The prototype `swaiva-app@43625ec` was imported into this folder as a new git repo via `git archive` (tracked files only, no history). Package name stays `swaiva_app` so existing tests compile unchanged.

## D-001 Firebase packages and pins
`firebase_core 5.2.0`, `firebase_ai 5.2.0`, `firebase_app_check 0.5.2`, `firebase_remote_config 7.1.0`, exact pins. `flutter pub get` added only new packages; no existing package changed version. `firebase_ai` depends on `firebase_auth` transitively; it is never imported, and an architecture test forbids importing it.

## D-002 Firebase is optional at build and run time
The google-services Gradle plugin (`4.6.0`) is applied only when `android/app/google-services.json` exists. `FirebaseBootstrap` maps any init failure to `CloudAvailability.notConfigured` and an App Check failure to `failed`; either way the cloud writer is disabled and the rest of the app is unaffected. Reasons stored on the result are exception codes or types only, never messages, so no user text can leak into logs.
Why: config files are secrets that must not be committed, so a fresh clone, CI, and tests must work without them.

## D-003 App Check providers
Debug builds (`kDebugMode`) use `AndroidDebugProvider`; the token comes from `--dart-define=APP_CHECK_DEBUG_TOKEN`, or from the SDK when that is empty. Release builds always use `AndroidPlayIntegrityProvider`.

## D-004 Remote Config (confirmed: model `gemini-2.5-flash` + RC)
Keys `gemini_model` (default `gemini-2.5-flash`) and `cloud_enabled` (default `true`). Startup activates cached values and fetches in the background (5 s timeout; minimum interval 1 min in debug, 1 h in release), so the network never blocks launch. Values are read **at call time** through `CloudConfigSource.current`. A blank or malformed model name falls back to the compiled default.

## D-005 Table names (owner: no preference → keep)
The existing `documents` / `observations` tables are kept and gain `profile_id`, instead of being renamed to the spec's `reports` / `results`. The column mapping is in `docs/BUILD_PLAN.md` §3.

## D-006 DB encryption (confirmed: encrypt now)
Planned for milestone 2: SQLite3MultipleCiphers through the `sqlite3` 3.x build hook (`source: sqlite3mc`), key in `flutter_secure_storage`, existing plaintext DBs encrypted in place with `PRAGMA rekey`.

## D-007 `sqlite3_flutter_libs` not added
It is end-of-life for `sqlite3` 3.x (`0.6.0+eol`). `sqlite3` 3.5.2 already bundles SQLite with FTS5 through build hooks, so the spec's intent (FTS5 on every phone) is met without it.
