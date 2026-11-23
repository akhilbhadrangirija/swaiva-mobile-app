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
SQLite3MultipleCiphers via the `sqlite3` 3.x build hook (`hooks: user_defines: sqlite3: source: sqlite3mc` in `pubspec.yaml`); same `sqlite3 3.5.2`, the hook downloads hash-pinned prebuilt binaries (MIT). Default cipher: ChaCha20-Poly1305 (authenticated). Implemented in `lib/core/database/db_encryption.dart`:
- Key: 32 random bytes from `Random.secure()`, hex, in `flutter_secure_storage` under `swaiva_db_key` (separate from the file-vault key `swaiva_master_key`). Applied with `PRAGMA hexkey`.
- A key-store **read error propagates**; a new key is generated only when the store has no key **and** the file is missing or plaintext. The new key is read back before use; if it did not persist, nothing is encrypted.
- Existing plaintext DB: migrate schema (plaintext) → copy to `*.pre-encryption.bak` → `PRAGMA hexrekey` → verify header, `quick_check` and per-table row counts → delete backup. On any failure the backup is restored and the DB opens **plaintext** (status `plaintextPendingEncryption`) so no data is lost; encryption retries next launch.
- A leftover backup at startup (crash mid-encryption) is restored unless the encrypted file fully verifies with the stored key.
- If the persistent DB cannot be opened (e.g. wrong key), the prototype's in-memory fallback is kept and **the file is never deleted or overwritten**.

## D-007 `sqlite3_flutter_libs` not added
It is end-of-life for `sqlite3` 3.x (`0.6.0+eol`). `sqlite3` 3.5.2 already bundles SQLite with FTS5 through build hooks, so the spec's intent (FTS5 on every phone) is met without it.

## D-008 Schema versioning and the foreign-key pragma
Migrations live in `lib/core/database/migrations.dart` on `PRAGMA user_version` (prototype = 0, now 2). Each step is one transaction. SQLite refuses `ALTER TABLE … ADD COLUMN … DEFAULT 1 REFERENCES …` on non-empty tables while foreign keys are on, and the pragma can't change inside a transaction, so the migrator lifts `foreign_keys` around the steps and runs `PRAGMA foreign_key_check` before each commit (violations roll the step back). Found by `migration_test.dart` on a populated prototype DB; fresh installs alone would have hidden it.

## D-009 How profile scoping is enforced
- Every `AppDatabase` method touching records takes `required int profileId`; reads, updates and deletes add `profile_id = ?`; joins match `profile_id` on both sides.
- Inserts of observations, medications, clinical events and FTS rows verify their `doc_id` belongs to the same profile (`ProfileMismatchException`), so a child row can never point at the other profile's document.
- Services (`GroundedQaService`, `QaToolDispatcher`, `VisitBriefService`, `DocumentVaultRepository`, `ChatNotifier`) take `profileId` in their constructor; providers rebuild them from `activeProfileIdProvider`. `ChatNotifier` refuses to answer if the QA service it reads belongs to a different profile (switch during a request).
- `app_settings` is app-wide (onboarding flag, preferences) and has no `profile_id`. The prototype's `ocr_fts` has no `profile_id` (FTS5 can't `ADD COLUMN`); it is scoped by joining `documents` until milestone 8 replaces it with `report_text`.
- Existing tests only gained the `profileId: 1` argument, with one exception: `local_llm_service_test` indexed FTS text for documents that did not exist, which the new ownership check rightly rejects, so that test now inserts its two documents first.

## D-010 Vault wipe scope
"Wipe vault" deletes every record of both profiles, the send log, the consent history (append-only triggers are lifted only inside the wipe transaction and recreated) and the parent profile. Profile 1 stays. Export (`exportAllData`) exports the active profile only.

## D-011 Profile names and the active profile
`profiles.display_name` is the source of truth. The prototype's `app_settings.user_profile_name` is copied into profile 1 once (only while profile 1 still has the default name "You"); renaming in the Privacy Center writes both, so older screens that read the setting stay correct. The active profile id is persisted in `app_settings.active_profile_id` and falls back to self when missing or unknown (e.g. after a wipe). While the parent is active, the shell greeting reads "Viewing <name>'s records" so it is always clear whose data is on screen.
