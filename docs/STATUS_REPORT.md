# Swaiva 2-day build: status report

As of 24 Nov 2026

## Summary

All 11 milestones in the spec's "In this build" list are built, tested and committed, but nothing has run on a real phone or against a real Firebase project yet. What's left is mostly setup and device testing for the owner, not code.

- **Code:** 14 commits on `main`, from the prototype baseline (d4209cb) to the arm64 packaging fix (5312783).
- **Tests:** 353 pass, 0 fail (the prototype started at 160). `flutter analyze` reports no issues.
- **Release build:** a 70.2 MB arm64-only APK (`dist/swaiva-release-arm64.apk`).
- **Not verified:** the Gemma model on a flagship phone, a real Gemini call, and Play Integrity App Check. Every test used fake writers.
- **Blocking real use:** there's no Firebase project or `google-services.json` yet, the Gemini data-use terms aren't confirmed, and release builds still use the debug signing key.

## Done (spec "In this build")

Every item from the spec's build list is in the code. The table runs in spec order, and the test counts are running totals.

| # | Spec item | What was built | Commit | Tests |
| --- | --- | --- | --- | --- |
| 1 | Firebase AI Logic + App Check | firebase_ai, App Check (debug provider in debug, Play Integrity in release), Remote Config (`gemini_model`, `cloud_enabled`). The app runs without `google-services.json`; the cloud path is then switched off. | 223a0fe | 177 |
| 2 | Migration: profiles, consents, send_log | Versioned migrations on `PRAGMA user_version` (0→3). Existing rows move to profile 1. Consents are append-only (enforced by triggers). The database is now encrypted (SQLite3MultipleCiphers). | 5adc224 | 213 |
| 3 | Profile switcher + Add a parent | Switcher chips on Home. Add a parent creates profile 2. The active profile is remembered, and every query is scoped by `profileId`. | bb3ac0a | 220 |
| 4 | Two AI paths with fallback | One `AnswerWriter`: Gemma via LiteRT-LM on flagships, Gemini via `CloudGateway` elsewhere. A device check picks one, falling back to cloud. Minimum Android version raised to 11 (SDK 30), arm64 only. | b19b22a, 2941004 | 276 |
| 5 | Consent per purpose + Privacy Center | A one-screen notice for each purpose (read_report, explain, visit_brief). For the parent, the phone is handed over and the parent taps "I agree". Three switches per profile, plus a send log showing counts only. | 4875e0e | 286 |
| 6 | Cloud extraction / manual entry | Everyday phones send scrubbed, date-free text to Gemini with a JSON schema, and results are reviewed before saving. With the switch off, results are entered by hand. Flagships keep on-device extraction. | f09bf9a | 302 |
| 7 | Fact ids, citation swap, number check | `GroundedAnswerer` is shared by both writers. Facts get `[fN]` ids, the number check and citation check run, and ids are swapped for the report name and date. Anything that fails gets the template answer. | 99cef05 | 322 |
| 8 | FTS5 report_text + router | `report_text` is a full-text index of scrubbed report text, written on every save; the old index was migrated and dropped. `AskRouter` sends value questions to SQL and open questions to full-text search. | 0d8a758 | 330 |
| 9 | Visit brief PDF + share | A brief built from SQL, plus up to 3 checked, cited doctor questions (Gemini only with visit_brief consent). Shared as a PDF through the share sheet. | c754441 | 336 |
| 10 | Demo data | Fictional data for both profiles; the parent's fasting glucose runs 95 → 104 → 110. Dates are relative to today, and every report has its PDF in the vault. | 7f8c8c6 | 346 |
| 11 | Tests + release build | Definition-of-done test file; 70.2 MB arm64-only release APK. | 1f23629, 5312783 | 353 |

## Privacy invariants

All 8 invariants are enforced in code and covered by tests. They are proven against fakes, not against a live Gemini endpoint.

| # | Invariant | How it is enforced | Test evidence |
| --- | --- | --- | --- |
| 1 | Records never leave the phone; only the purpose, the de-identified question and facts are sent | `CloudGateway` builds the payload from facts only, and `PayloadGuard` rejects names, phones, IDs and absolute dates | DoD 4: 20+ payloads, with identifiers planted in questions and report text, all pass the guard |
| 2 | Turning a switch off stops calls, including queued ones | Consent is re-checked just before each queued network call | `cloud_gateway_test`: a queued call is dropped after the switch is turned off |
| 3 | Consents are append-only; the parent agrees themselves | Database triggers block UPDATE and DELETE; granting for the parent requires `agreedBySubject` | `consent_repository_test`, consent notice widget tests |
| 4 | send_log never stores payload text | The table has no text column (id, profile, purpose, provider, model, fact_count, chars_sent, sent_at) | `cloud_gateway_test` log-row checks |
| 5 | One profile's data never appears in the other's | Every DAO method requires `profileId`; writes across profiles throw `ProfileMismatchException` | DoD 3, `profile_isolation_test`, `doctor_questions_test` |
| 6 | Every number in an answer exists in the facts | `NumberCheck` in `GroundedAnswerer`; anything that fails gets the template answer | `grounding_test`, number check tests |
| 7 | Payload logging is debug-only | The log call is wrapped in `if (kDebugMode)` and stripped from release builds | Architecture test; the log string is absent from release `libapp.so` |
| 8 | No Firebase product that stores health data; no secrets committed | Only firebase_core, firebase_ai, firebase_app_check and firebase_remote_config; `.gitignore` covers the config files and debug tokens | Architecture test (only the gateway imports firebase_ai) |

## Definition of Done

Four of the five checks pass in tests. The first one, "on both phones", still needs real hardware to be fully met.

| Done when | Status | Evidence |
| --- | --- | --- |
| The same question gets a cited, correct answer on both phones | Passes in tests; not run on phones | DoD 1: the Gemma and Gemini paths give identical cited text on demo data (fake writers) |
| Turning a switch off stops cloud calls, and the log shows each call | Pass | DoD 2, `cloud_gateway_test`, `consent_privacy_center_test` |
| The parent's data never appears in the user's answers | Pass | DoD 3: 8 questions on demo data; none show 95, 104 or 110, or the parent's lab |
| No absolute date, name or ID in any payload sent to Gemini | Pass | DoD 4: 20+ payloads across 3 purposes and both profiles |
| All existing tests still pass | Pass | All 28 prototype test files are still green; only `profileId` arguments were added |

The checks live in `test/dod/definition_of_done_test.dart`.

## Pending

Seven items are left. The first three block real use; the rest are hardening or optional.

- [ ] **Firebase project setup (owner).** Create the project, add `android/app/google-services.json`, enable AI Logic and App Check, and register the debug token (steps are in the README). Until then the cloud path shows "not configured".
- [ ] **Confirm the Gemini data-use terms (owner).** On the unpaid Developer API tier, Google may use prompts to improve its products. The app keeps the fictional-data banner on and uses demo data only until this is decided.
- [ ] **Test on real phones (owner).** Install the release APK on one flagship (8 GB+ RAM, Android 11+) and one everyday phone, then download Gemma (2.58 GB) from the Privacy Center on the flagship. Gemma via LiteRT-LM, the real Gemini call and Play Integrity have never run on hardware.
- [ ] **Release signing.** Release builds still use the debug signing key from the prototype. A real keystore is needed before Play Store upload.
- [ ] **Reminders (optional).** Not built; the spec says to drop it first.
- [ ] **WhatsApp share-in (optional).** It came with the prototype and is only wired into the new import flow; it hasn't been tested end to end with two profiles.
- [ ] **Build machine disk space.** Release builds need about 1.5 GB free, and the Gemma file needs another 2.6 GB on the test phone.

## Out of scope (by spec)

The spec excludes these from this build, so they were left out on purpose, not left behind:

- Accounts or login
- Cloud storage of records, Firestore, Realtime Database
- Push notifications, Analytics, Crashlytics
- Family sync across phones: both profiles live on the same phone
- Children's profiles
- ABDM import
- MedGemma tuning

Decisions the spec left open are recorded in `docs/DECISIONS.md` (D-000 to D-027), and the plan with per-milestone notes is in `docs/BUILD_PLAN.md`.
