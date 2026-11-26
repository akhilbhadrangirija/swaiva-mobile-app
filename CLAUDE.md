# CLAUDE.md — Swaiva

Flutter (Android first) personal health memory. Records stay on the phone. Spec: `Swaiva — Technical spec for the 2-day build.pdf`; on branch `feat/pairing-alerts` the "Pairing and family alerts demo plan" replaces the two-profile scope (D-029, D-030; build before it is tagged `showcase-2026-11-27`). Plan/progress: `docs/BUILD_PLAN.md`. Decisions: `docs/DECISIONS.md` (record every technical choice the spec doesn't dictate there).

## Commands
- `flutter pub get`
- `flutter analyze` (must report no issues)
- `flutter test` (all must pass; baseline before this build was 160, now 588)
- `flutter build apk --debug`; release: `flutter build apk --release --target-platform android-arm64`

## Architecture
- State: Riverpod 2, hand-written providers (no codegen). Routing: go_router.
- DB: raw `package:sqlite3` (SQLite3MultipleCiphers build via pubspec `hooks`) in `lib/core/database/app_database.dart`; opened encrypted by `db_encryption.dart` (key `swaiva_db_key` in `flutter_secure_storage`). Schema changes = a new step in `migrations.dart` (`PRAGMA user_version`), never edits to old steps. Files: AES-256-GCM in `core/security/encrypted_vault.dart`.
- Profiles: one owner per phone (`ProfileIds.self = 1`). `activeProfileIdProvider` always returns 1; profile-scoped services still take `profileId` and DAO methods still filter by it.
- Pipeline: import → ML Kit OCR → PII scrub (`core/security/pii_scrubber.dart`) → SQLite → Ask router (rule-based Dart: value questions → SQL, open questions → FTS5) → facts with ids → writer → number check + citation swap.
- Theme (D-038, Emerald D-052): colours only from `SwaivaColors` (`context.sw`, dark + light) in `lib/app/theme/swaiva_colors.dart`; fonts `Swaiva Sans` / `Swaiva Display` bundled in `assets/fonts/`; shared parts in `lib/shared/widgets/sw_components.dart` and `sw_cards.dart`. No raw colour literals in screens (architecture test); contrast pairs checked in `test/unit/theme/contrast_test.dart`.
- New feature areas are feature-first: `lib/features/<area>/{data,domain,presentation}`.
- Firebase: `core/firebase/firebase_bootstrap.dart` (init + App Check), `core/cloud/cloud_config.dart` (Remote Config). Firebase is optional; missing config ⇒ cloud path disabled.
- Writers (`lib/core/ai/writer/`): `AnswerWriter`, `OnDeviceWriter` (Gemma via flutter_edge_ai + litertlm), `CloudWriter` (Gemini via `CloudGateway`), `WriterSelector` (build override, then Privacy Center choice `WriterPreference`, then device check; fallback; `--dart-define=SWAIVA_AI_PATH=cloud|ondevice`).
- Grounding (`lib/core/ai/grounding/`, shared by both writers): `FactBuilder` → `FactPromptBuilder` → writer → `GroundedAnswerer` (number check, known ids, ≥1 citation; `answerStream` checks each sentence before it shows) → `CitationSwapper`, else `TemplateAnswer`. The only other path that shows writer text is `GeneralAnswerer` (D-031); never add another.
- Ask: `AskRouter` (rules) → value questions to SQL tools (`QaToolDispatcher`), open questions to `report_text` FTS5 → facts → answerer.
- Consent: `ConsentRepository` (append-only; every switch belongs to the owner), `ConsentNoticeSheet` / `ensureCloudConsent`, Privacy Center `CloudPrivacySection` (Gemini switches `ConsentPurpose.gemini` + send log). `share_alerts` is switched in Family.
- Extraction: flagships = prototype on-device extractor; everyday = `ReportReadFlow` (Gemini with read_report consent, else manual) → `DraftReviewScreen` → `DraftSaver`.
- Visit brief: SQL template + `DoctorQuestions` (≤3, checked) → PDF → share_plus.
- Demo data: `lib/features/demo/demo_seed.dart` (fictional, one owner: 95 and 104 seeded; the 110 report is saved live via Family › Save the demo report).
- Family (pairing demo): `lib/features/family/` — `FamilyBackend` (Firestore impl + test fake), `PairingService` (QR invite/join/unpair), `AlertService` (alert after a reviewed save, inbox sync), `FamilyScreen`. Backend: `setup/setup.sh <project-id>` (rules, index, functions).

## Privacy invariants (enforced in code and tests; never weaken)
1. Records never leave the phone. Gemini gets only: purpose, de-identified question, facts (test, value, unit, printed range, relative date). Family alerts carry only test names, above/below, "lab report" and a relative date — never values, names or exact dates.
2. Turning a consent switch off stops cloud calls for that purpose immediately, including queued calls.
3. `consents` is append-only (new row per change).
4. `send_log` never stores payload text: id, profile_id, purpose, provider, model, fact_count, chars_sent, sent_at.
5. Every query/repository method takes a required `profileId` and filters by it (always 1 now; keep the parameter).
6. Every number in an AI answer about the records must exist in the given facts; otherwise show the template answer. Only exception: `GeneralAnswerer` (questions matching no record, no facts sent) — labelled "General information, not from your reports.", own sentence checks, never claims the person's results (D-031).
7. Payload logging is `kDebugMode`-only.
8. Firebase products: Core, AI Logic, App Check, Remote Config; plus, for the pairing demo only, anonymous Auth, Firestore (pairs + value-free alerts) and Messaging (push with no health detail), imported only in `lib/features/family/data/` (architecture test). No RTDB, Storage, Analytics, Crashlytics. Never commit `google-services.json`, `firebase_options.dart` or App Check debug tokens.
9. Pairing codes never leave the screen (Firestore sees the SHA-256). The paired person's name is stored only on the phone. Alerts are deleted from Firestore once received, on unpair, or after 7 days. Never call alerts "encrypted" in the UI.

## Rules
- Only `lib/core/cloud/cloud_gateway.dart` may import `package:firebase_ai` (architecture test enforces). Gateway order per call: consent check → payload from facts only → payload guard (no names, phones, IDs, absolute dates) → call → `send_log` row.
- Not in this build: email/phone login, cloud storage of records, end-to-end encryption of alerts, check codes, more than one pair, children's profiles, ABDM import, MedGemma tuning.
- Don't change existing behaviour the spec keeps: on-device extraction, trend maths in Dart, PII scrub, encryption, cited answers. Don't upgrade unrelated packages; pin new ones exactly.
- Fictional demo data only until the Gemini data-use terms are confirmed.
- Commits: conventional (`feat:`, `fix:`, `test:`, `chore:`, `docs:`), one milestone at a time.
- Don't run `dart format` on whole folders: it reformats prototype files and buries real diffs. Format only files you wrote.
- `file_picker 8.3.7` pins `win32 ^5`; packages needing `win32 6` (device_info_plus 13, share_plus 13) are held back (D-012). Don't upgrade file_picker without asking.
- Definition-of-done checks live in `test/dod/definition_of_done_test.dart`; keep them green.

@AGENTS.md
