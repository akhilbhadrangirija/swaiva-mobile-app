# CLAUDE.md — Swaiva

Flutter (Android first) personal health memory. Records stay on the phone. Spec: `Swaiva — Technical spec for the 2-day build.pdf`. Plan/progress: `docs/BUILD_PLAN.md`. Decisions: `docs/DECISIONS.md` (record every technical choice the spec doesn't dictate there).

## Commands
- `flutter pub get`
- `flutter analyze` (must report no issues)
- `flutter test` (all must pass; baseline before this build was 160, now 353)
- `flutter build apk --debug`; release: `flutter build apk --release --target-platform android-arm64`

## Architecture
- State: Riverpod 2, hand-written providers (no codegen). Routing: go_router.
- DB: raw `package:sqlite3` (SQLite3MultipleCiphers build via pubspec `hooks`) in `lib/core/database/app_database.dart`; opened encrypted by `db_encryption.dart` (key `swaiva_db_key` in `flutter_secure_storage`). Schema changes = a new step in `migrations.dart` (`PRAGMA user_version`), never edits to old steps. Files: AES-256-GCM in `core/security/encrypted_vault.dart`.
- Profiles: ids fixed (`ProfileIds.self = 1`, `ProfileIds.parent = 2`). Active profile = `activeProfileIdProvider`; profile-scoped services take `profileId` in their constructor.
- Pipeline: import → ML Kit OCR → PII scrub (`core/security/pii_scrubber.dart`) → SQLite → Ask router (rule-based Dart: value questions → SQL, open questions → FTS5) → facts with ids → writer → number check + citation swap.
- New feature areas are feature-first: `lib/features/<area>/{data,domain,presentation}`.
- Firebase: `core/firebase/firebase_bootstrap.dart` (init + App Check), `core/cloud/cloud_config.dart` (Remote Config). Firebase is optional; missing config ⇒ cloud path disabled.
- Writers (`lib/core/ai/writer/`): `AnswerWriter`, `OnDeviceWriter` (Gemma via flutter_edge_ai + litertlm), `CloudWriter` (Gemini via `CloudGateway`), `WriterSelector` (device check + fallback; `--dart-define=SWAIVA_AI_PATH=cloud|ondevice`).
- Grounding (`lib/core/ai/grounding/`, shared by both writers): `FactBuilder` → `FactPromptBuilder` → writer → `GroundedAnswerer` (number check, known ids, ≥1 citation) → `CitationSwapper`, else `TemplateAnswer`. Never add a second path that accepts writer text.
- Ask: `AskRouter` (rules) → value questions to SQL tools (`QaToolDispatcher`), open questions to `report_text` FTS5 → facts → answerer.
- Consent: `ConsentRepository` (append-only, parent must agree themselves), `ConsentNoticeSheet` / `ensureCloudConsent`, Privacy Center `CloudPrivacySection` (switches + send log).
- Extraction: flagships = prototype on-device extractor; everyday = `ReportReadFlow` (Gemini with read_report consent, else manual) → `DraftReviewScreen` → `DraftSaver`.
- Visit brief: SQL template + `DoctorQuestions` (≤3, checked) → PDF → share_plus.
- Demo data: `lib/features/demo/demo_seed.dart` (fictional, both profiles).

## Privacy invariants (enforced in code and tests; never weaken)
1. Records never leave the phone. The cloud gets only: purpose, de-identified question, facts (test, value, unit, printed range, relative date).
2. Turning a consent switch off stops cloud calls for that purpose immediately, including queued calls.
3. `consents` is append-only (new row per change). The parent's profile needs the parent's own "I agree".
4. `send_log` never stores payload text: id, profile_id, purpose, provider, model, fact_count, chars_sent, sent_at.
5. Every query/repository method takes a required `profileId` and filters by it. One profile's data never appears in the other's answers, search or visit brief.
6. Every number in an AI answer must exist in the given facts; otherwise show the template answer.
7. Payload logging is `kDebugMode`-only.
8. No Firebase product that stores/transmits health data (no Firestore, RTDB, Auth, Analytics, Crashlytics, Messaging). Never commit `google-services.json`, `firebase_options.dart` or App Check debug tokens.

## Rules
- Only `lib/core/cloud/cloud_gateway.dart` may import `package:firebase_ai` (architecture test enforces). Gateway order per call: consent check → payload from facts only → payload guard (no names, phones, IDs, absolute dates) → call → `send_log` row.
- Not in this build: accounts/login, cloud storage of records, push, family sync, children's profiles, ABDM import, MedGemma tuning.
- Don't change existing behaviour the spec keeps: on-device extraction, trend maths in Dart, PII scrub, encryption, cited answers. Don't upgrade unrelated packages; pin new ones exactly.
- Fictional demo data only until the Gemini data-use terms are confirmed.
- Commits: conventional (`feat:`, `fix:`, `test:`, `chore:`, `docs:`), one milestone at a time.
- Don't run `dart format` on whole folders: it reformats prototype files and buries real diffs. Format only files you wrote.
- `file_picker 8.3.7` pins `win32 ^5`; packages needing `win32 6` (device_info_plus 13, share_plus 13) are held back (D-012). Don't upgrade file_picker without asking.
- Definition-of-done checks live in `test/dod/definition_of_done_test.dart`; keep them green.
