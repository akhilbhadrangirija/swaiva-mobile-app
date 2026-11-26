---
title: Functionalities & Architecture Overview
description: What Swaiva does for the person using it, and how the code is put together to do it, as built on main (1.0.1+2). Replaces the prototype-era docs/ARCHITECTURE.md as the current picture.
status: open
createdDate: 2026-11-26
modifiedDate: 2026-11-26
scope: main @ 7363449
---

# Swaiva: Functionalities & Architecture Overview

Swaiva is a personal health memory for Android, built in Flutter. A person imports lab reports, Swaiva reads the values, keeps everything encrypted on the phone, shows trends, answers questions with a citation to the report each number came from, and builds a visit brief for the doctor. Cloud AI (Gemini) is optional, off until the person agrees, and only ever receives de-identified facts. A paired family member can get a value-free alert when a new report has a result outside the lab's printed range.

This document describes `main` at `7363449` (version `1.0.1+2`, schema v6, 733 tests passing on 26 Nov 2026). The card-based UI redesign and the universal APK build live on `feat/card-redesign` and are not covered here. Decision numbers (D-0xx) refer to `docs/DECISIONS.md`; the older files in `docs/` (ARCHITECTURE, API_CONTRACTS and others) describe the prototype and are out of date.

---

## 1. Stack at a glance

| Concern | Choice | Where |
|---|---|---|
| UI | Flutter, Material 3, light and dark themes from `SwaivaColors` tokens | `lib/app/theme/`, `lib/shared/widgets/sw_components.dart` |
| State | Riverpod 2, hand-written providers, no codegen | `*_providers.dart` per feature |
| Routing | go_router, `StatefulShellRoute.indexedStack` with 5 tabs | `lib/app/router/` |
| Database | `package:sqlite3` built as SQLite3MultipleCiphers (pubspec `hooks`), FTS5 | `lib/core/database/` |
| File storage | AES-256-GCM files in `<appDocs>/swaiva_vault` | `lib/core/security/encrypted_vault.dart` |
| Keys | `flutter_secure_storage` (encrypted shared preferences): `swaiva_db_key`, `swaiva_master_key` | `db_encryption.dart`, `keystore_provider.dart` |
| OCR and scanning | ML Kit text recognition and document scanner | `lib/features/extraction/data/ocr_reader.dart` |
| On-device AI | Gemma 4 E2B via flutter_edge_ai + LiteRT-LM (flagship phones) | `lib/core/ai/writer/on_device_writer.dart` |
| Cloud AI | Gemini through Firebase AI Logic, one gateway file | `lib/core/cloud/cloud_gateway.dart` |
| Firebase | Core, AI Logic, App Check, Remote Config; for the family demo only: anonymous Auth, Firestore, Messaging | `lib/core/firebase/`, `lib/features/family/data/` |
| Charts, PDF, share | fl_chart, pdf, share_plus 12.0.2 | Trends, visit brief |
| Lock | local_auth (biometric or device PIN) plus a native `isDeviceSecure` check | `lib/core/security/`, `MainActivity.kt` |

---

## 2. Functionalities

### 2.1 First run (onboarding)
- Four slides: the encrypted vault, provenance (every number links to its report), trends, and Ask and prep.
- Finish with or without sample data. Sample data seeds two fictional fasting-glucose reports (95 and 104 mg/dL) for the owner (`DemoSeed.seedOwner`).
- Sets `has_completed_onboarding`; later launches open on Timeline.

### 2.2 Home
- Hero card, quick actions (scan, upload, add record), an Ask card, a health-story card and the most recent timeline items.
- "Visit brief" jumps to the Ask tab and opens the brief.
- A Family card shows the pairing state and unread alerts.

### 2.3 Adding a record
Entry points: the centre "Add a record" button, Home's quick actions, and Android share-in (`receive_sharing_intent`).
- **Scan**: ML Kit document scanner, up to 10 pages.
- **Upload**: file picker for PDF, JPG, JPEG and PNG, several at a time.
- Each file is encrypted into the vault and gets a `documents` row, then goes down one of three reading paths (section 3.5):
  - **Flagship phone**: read on the phone and saved straight away (prototype extractor).
  - **Everyday phone, "Read reports with Google AI" on**: OCR on the phone, PII scrubbed, dates removed, Gemini suggests rows, the person reviews them, nothing is saved until Save.
  - **Everyday phone, consent off or cloud unavailable**: rows read on the phone pre-fill the same review screen (D-042); nothing is sent.
- The review screen flags values that look misread ("Check this value against the report", D-047) but still lets the person save.

### 2.4 Timeline
- Reverse-chronological list of reports with search, filter chips and an "abnormal only" filter.
- Per report: open it, delete it, or "Extract facts" (runs the on-device extractor again; saves without the review screen).
- Tapping a result opens the single-row editor (`ReviewScreen`), which marks the row as verified by the user.

### 2.5 Report viewer (provenance)
- Opens the decrypted report. Images show the page with the tapped row highlighted; PDFs and demo reports show a rebuilt table of the stored rows.
- From here: edit a row, extract facts now, delete the report.
- Every citation in Ask and every trend point leads here.

### 2.6 Trends
- One chart per test with at least two readings (fl_chart), time-range tabs, and a toggle between "latest vs previous" and "earliest vs latest".
- Maths is plain Dart (`TrendCalculator`): readings grouped by dictionary code, only readings in the latest reading's unit compared, absolute and percentage change. Tests with one reading are listed separately.
- Tapping a point opens the report viewer.

### 2.7 Ask
A chat about the person's own records.
- Value questions ("last HbA1c", "glucose trend", "what's out of range") are answered from SQL. Open questions search the report text (FTS5).
- Answers are written by Gemma on the phone or by Gemini, depending on the phone and the person's choice. Every number must come from the records and every claim must cite a report. Anything that fails a check is replaced by a template answer built in code.
- Answers stream sentence by sentence; each sentence is checked before it is shown.
- Shown with each answer: the writer badge (for example "Gemma 4 · Offline" or "Gemini · Cloud"), sources ("Sources (n)", tap to open the report), trend and calculation cards, and a disclaimer.
- Questions that match no record, or general questions ("why fast before a sugar test?"), get a general answer labelled "General information, not from your reports." (D-031, D-033).
- Questions about emergencies, diagnosis or prescriptions are deflected with a safety message (`SafetyGuardrail`).
- History is kept in `chat_messages` and can be cleared.

### 2.8 Visit brief
- Built from the Ask tab, or by asking something like "prepare for my visit".
- A PDF covering the last six months by default: out-of-range results and their trends, medicines, clinical findings, and suggested questions for the doctor. It ends with a disclaimer that the app is not a medical device.
- The suggested questions are fixed rules (from abnormal trends, plus one about current medicines). With consent, up to 3 more are written by AI and checked like Ask answers (`DoctorQuestions`).
- Shared through the phone's share sheet.

### 2.9 You (Privacy Center)
- **Google AI switches**, one per purpose: read reports, explain results, visit brief questions. Turning one on shows the notice; turning it off stops calls at once.
- **Answers written by**: Automatic, On this phone (Gemma), or Google AI (Gemini).
- **Send log**: every cloud call, with purpose, model, fact count and characters sent. The text itself is never stored.
- **On-device model**: download and verify the Gemma file.
- **Vault**: app lock on or off, "Lock vault now", export all data (decrypted files plus `swaiva_export.json`), and wipe the vault (also unpairs).
- **Appearance**: light, dark or system.

### 2.10 App lock
- Locks on launch and after 60 s in the background; unlocks with a biometric or the phone PIN.
- On a phone with no screen lock, the app does not lock and says why (D-037). Records stay encrypted at rest either way.

### 2.11 Family (pairing demo)
- **Pair two phones by QR.** One phone shows an invite that lasts 10 minutes; the other scans it. Each phone names the other locally.
- **Share alerts** (off by default, own consent). After a reviewed save, if any result is above or below the range printed on that report, the paired person gets an alert such as "<name>'s new report: Fasting Glucose above the lab's printed range." Alerts carry no values, no names and no exact dates.
- **Inbox**: received alerts are copied to the phone and deleted from Firestore.
- **Unpair** from either phone.
- "Save the demo report" saves the third fictional report (110 mg/dL) through the review screen, so the demo alert fires.
- Pairing and alerts are switched off unless Remote Config `pairing_enabled` and `alerts_enabled` are true.

---

## 3. Architecture

### 3.1 Code layout

```
lib/
  main.dart                 start-up
  app/                      SwaivaApp, router + shell, theme tokens, constants
  core/
    database/               AppDatabase (DAO), migrations, encryption, models
    security/               encrypted vault, keys, PII scrubber, app lock, biometrics
    normalizer/             biomarker dictionary, printed numbers, OCR token check, legacy codes
    ai/
      writer/               AnswerWriter, OnDeviceWriter, CloudWriter, WriterSelector, device check
      grounding/            Fact, FactBuilder, prompt, GroundedAnswerer, checks, templates, GeneralAnswerer
      local_document_extractor.dart, safety_guardrail.dart, local_ai_model_manager.dart, ...
    cloud/                  CloudGateway (only firebase_ai importer), PayloadGuard, CloudConfig
    firebase/               bootstrap (init + App Check), providers
  features/<area>/{data,domain,presentation}
    onboarding home timeline trends provenance_viewer vault extraction
    qa (Ask) appointment_prep visit_brief consent privacy_center privacy_firewall
    family demo profiles
  shared/widgets/           sw_components and small shared widgets
setup/                      Firebase backend for the family demo (rules, index, functions, setup.sh)
android/.../MainActivity.kt one MethodChannel: swaiva/device_security › isDeviceSecure
```

Dependencies point inward: presentation → domain → `core`. Features talk to Firebase only through `CloudGateway` (AI) and the `FamilyBackend` interface (pairing), which architecture tests enforce.

### 3.2 Start-up (`lib/main.dart`, `lib/app/app.dart`)

1. `AppDatabase.open()`: opens and decrypts the database, encrypts a plaintext one in place, and runs migrations. On any error the app falls back to an in-memory database for that session.
2. `VaultOrphans.sweep` (fire and forget) deletes vault files whose rows a migration removed.
3. `FirebaseBootstrap.run()` returns `ready`, `notConfigured` or `failed`. When ready, Remote Config is loaded; otherwise defaults apply. Cloud failure only turns off cloud features.
4. The first route is `/timeline` after onboarding, `/onboarding` before.
5. `ProviderScope` is started with overrides for the database, cloud availability and the config source.
6. After the first frame, `FamilyStartup.run` signs in anonymously, registers the push token and syncs the inbox. The inbox syncs again on every resume.
7. `AppLockGuard` wraps the whole app.

### 3.3 Navigation (`lib/app/router/`)

| Route | Screen | Kind |
|---|---|---|
| `/onboarding` | `OnboardingScreen` | root |
| `/home` | `HomeScreen` | tab 0 |
| `/timeline` | `TimelineScreen` | tab 1 |
| `/trends` | `TrendsScreen` | tab 2 |
| `/ask-prep` | `AskPrepScreen` (Ask and visit brief) | tab 3 |
| `/you` | `PrivacyVaultCenterScreen` | tab 4 |
| `/family` | `FamilyScreen` | root |
| `/privacy-vault` | `PrivacyVaultCenterScreen` | root |
| `/audit-history` | `AuditHistoryScreen` | root |
| `/provenance-viewer` | `ProvenanceViewerScreen` (extra: documentId, page, bbox, observationId…) | root |
| `/review-screen` | `ReviewScreen` (extra: `ObservationEntry`) | root |

`AppShell` adds the bottom bar, the centre "Add a record" button, the Family alerts icon and share-in handling. `DraftReviewScreen` and `PairScanScreen` are pushed with `MaterialPageRoute`, not routes.

### 3.4 Data layer

**Database.** The file is `swaiva_vault.db`, encrypted by SQLite3MultipleCiphers with `PRAGMA hexkey`. The key is 32 random bytes stored as `swaiva_db_key`. A plaintext database from the prototype is encrypted in place:
1. Back up the file.
2. Run `hexrekey`.
3. Verify the header, open the file with the key, run `quick_check` and compare row counts.
4. Delete the backup.

If any step fails, the backup is restored and the next launch tries again (D-006). `transaction()` uses savepoints and nests.

| Table | Holds | Added |
|---|---|---|
| `documents` | report metadata, vault path, status (QUEUED…VERIFIED/FAILED), report date | base |
| `observations` | one result: dictionary code, printed name, value, unit, printed range, flag, page, bbox, confidence, user-verified | base |
| `medications`, `clinical_events` | medicines; findings, impressions, procedures, follow-ups | base |
| `chat_messages` | Ask history with engine, citations, latency | base |
| `app_settings` | key/value (onboarding, `answer_writer`, `vault_orphans`, appearance…) | base |
| `cloud_consent_logs` | prototype disclosure audit (see section 5) | base |
| `profiles` | the owner (id 1) | v1 |
| `consents` | append-only consent rows (triggers block UPDATE and DELETE) | v1, rebuilt in v5 |
| `send_log` | one row per cloud call or alert, no payload column | v1, rebuilt in v5 |
| `report_text` | FTS5 over scrubbed report text (`report_id`, `profile_id` unindexed) | v3 |
| `family_pair`, `family_inbox` | the one pair (with the peer's local name), received alerts | v5 |

**Migrations** (`migrations.dart`, `PRAGMA user_version`; each step runs in `BEGIN IMMEDIATE` and ends with a foreign-key check):

| Step | Change |
|---|---|
| v1 | profiles, consents with triggers, send_log |
| v2 | `profile_id` on the six record tables, plus indexes |
| v3 | `report_text` FTS5, copied scrubbed from `ocr_fts`, which is then dropped |
| v4 | single owner: delete profile 2's data and queue its vault files as orphans (D-029) |
| v5 | `share_alerts` purpose; `family_pair`, `family_inbox` (D-030) |
| v6 | rename `canonical_code` to the dictionary codes (`LegacyCodes`) |

**Profile scoping.** There is one owner per phone. `activeProfileIdProvider` always returns `ProfileIds.self = 1`, but every DAO method still takes `profileId` and filters by it (invariant 5).

**Files.** Each file is stored as `[12-byte nonce][16-byte MAC][ciphertext]` (AES-256-GCM). The master key is `swaiva_master_key`. Deleting a file or wiping the vault overwrites with zeros before deleting.

**Normalizer.**
- `assets/data/biomarker_dictionary.json` 1.2.0 holds 110 tests in 18 categories, with 521 aliases and canonical units.
- `matchCanonicalCode` tries an exact alias, then a whole-word match (longest first), then a prefix.
- `standardizeUnit` maps unit spellings to the canonical units. `computeAbnormalFlag` compares the value with the printed range.
- `PrintedNumber` reads Indian grouping (`1,50,000`) and decimal commas. `ocr_token_verifier` lowers confidence when a value isn't in the OCR text.

### 3.5 Import and extraction

```
Scan / pick / share-in
  └─ DocumentVaultRepository.ingestBytes → encrypted file + documents row
       └─ ExtractionRouter.choose(isFlagship, readReportGranted, cloudReady)
            ├─ onDevice  → LocalDocumentExtractor.extractAndSaveDocument
            │                (ML Kit layout pass / pdf text → rows saved directly, low confidence flagged)
            ├─ cloud     → MlKitOcrReader → PiiScrubber → [DATE] → CloudGateway.extractReport (JSON schema)
            │                → keep rows whose value is printed in the text → DraftReviewScreen
            └─ manual    → MlKitOcrReader.localRows or OnDeviceDrafts.fromText → DraftReviewScreen
                                                                   │
                                     Save ─→ DraftSaver.save (one transaction: observations,
                                             flags from printed range, scrubbed report_text,
                                             document VERIFIED) ─→ notifyFamilyOfSavedReport
```

- **Flagship test** (`DeviceCheck.isFlagship`): Android, SDK ≥ 30, arm64-v8a, RAM ≥ 7 GB. `--dart-define=SWAIVA_AI_PATH=cloud|ondevice` overrides it.
- **Cloud rows that fall back.** If Gemini returns nothing or fails, the rows read on the phone are used instead.
- **What a draft keeps.** A draft keeps a value, range and unit only if they are printed in the report (`DraftResult.isPrintedIn`). `OnDeviceDrafts.checkFor` marks values that look misread.
- **Flagship saves skip review**, so they do not send family alerts. The timeline's and report viewer's "Extract facts" also use this direct path.

### 3.6 Ask pipeline

Entry point: `GroundedQaService.streamQuestionResponse`, called from `ChatNotifier.sendMessage`.

```
question
 ├─ intent shortcuts answered in code (greeting, overview, help, thanks, follow-up…)
 ├─ SafetyGuardrail.evaluate → deflect (emergency / diagnosis / prescription)
 ├─ AskRouter.isGeneralQuestion → GeneralAnswerer (no facts sent)
 ├─ AskRouter.route == fts → report_text search → facts from matching reports' results
 │                                                  (no hit → GeneralAnswerer)
 └─ QaToolDispatcher.tryDispatch (SQL)
       get_test_history(test, last_n) · get_out_of_range_tests · get_recent_report_summary
       (no tool matched → FTS; known test with no results → GeneralAnswerer)
            ↓
 FactBuilder (≤ 8 readings, newest first, plus computed "change since previous report")
            ↓
 FactPromptBuilder → WriterSelector → Gemma | Gemini
            ↓
 GroundedAnswerer.answerStream (per sentence: cited, ids known, every number in the facts)
            ↓ pass                                   ↓ any failure / writer error
 CitationSwapper ([fN] → source marker)      TemplateAnswer from the facts
```

- **`AskRouter`** sends a question to SQL when it names a known test or uses value words (last, latest, trend, compare, history, out of range…). Everything else goes to full-text search. General and advice questions skip the records entirely (D-033).
- **Facts.** A fact line is the only thing sent: `[fN] test: value unit (printed range X), relative date`. Report titles, lab names and dates stay on the phone and are swapped in after the check (D-022, D-034).
- **`GeneralAnswerer`** is the only other place that shows writer text. It sends no facts and labels its answer. It refuses sentences that cite facts, tell the person to change a medicine, diagnose, or make claims about the person's results.

### 3.7 Writers

`WriterSelector` decides, per call, in this order:
1. The build override `SWAIVA_AI_PATH`.
2. The Privacy Center choice `WriterPreference` (`auto`, `ondevice`, `cloud`; stored in `app_settings.answer_writer`).
3. On `auto`: Gemma on a flagship phone, Gemini otherwise.
4. If Gemma is missing, unverified or fails, it is marked failed for the session and Gemini is used.
5. If Gemini is blocked and Gemma can run, Gemma writes instead.
6. A stream falls back only before its first piece.

| Writer | Engine | Notes |
|---|---|---|
| `OnDeviceWriter` | `gemma-4-E2B-it.litertlm` (2,588,147,712 bytes, SHA-256 verified in an isolate) | temperature 0.2, topK 1, ≤ 400 output tokens; `stopGeneration` on a failed sentence |
| `CloudWriter` | Gemini via `CloudGateway` (model from Remote Config, default `gemini-3.8-flash`) | temperature 0.2, ≤ 1024 output tokens |

### 3.8 Cloud gateway, consent and config

**`CloudGateway`**, for every call:
1. Check, in order: cloud availability is `ready`; the Remote Config kill switch `cloud_enabled` is on; the consent has been answered; the consent is granted.
2. Build the payload from the facts only. The question goes through `QuestionDeidentifier`: PII scrub, dates to `[DATE]`, names to "the person".
3. `PayloadGuard.verify` refuses absolute dates, emails, phone numbers, Aadhaar numbers, UUIDs, 8+ digit numbers, ID labels (UHID, MRN, ABHA…), name fields, an honorific followed by a name, and any profile name.
4. Wait in a single queue, then **check consent again**, so calls queued before a switch went off are stopped.
5. Make the call. Streams check consent again before each piece.
6. In `finally`, write a `send_log` row (provider, model, fact count, characters). Calls blocked before sending leave no row.

Payload printing happens only under `kDebugMode`.

**Consent** (`ConsentRepository`, append-only):

| Purpose | Used for | Switched in |
|---|---|---|
| `read_report` | Gemini reads OCR text on everyday phones | Privacy Center |
| `explain` | Ask answers, general answers, the Gemini writer choice | Privacy Center, or the notice on first use |
| `visit_brief` | AI doctor questions | Privacy Center, or the notice on first use |
| `share_alerts` | family alerts (not a Gemini call) | Family |

A consent counts only if the latest row is a grant made under the current notice version (`v1`). `ensureCloudConsent` shows the notice the first time; after that the person's answer stands.

**Remote Config keys** (`CloudConfigKeys`):

| Key | Default | Effect |
|---|---|---|
| `gemini_model` | `gemini-3.8-flash` | model for the cloud writer; an invalid value falls back to the default |
| `cloud_enabled` | true | kill switch for all Gemini calls |
| `pairing_enabled` | false | shows the pairing UI |
| `alerts_enabled` | false | allows sending and fetching alerts |

**App Check**: the Play Integrity provider in release builds; in debug, the debug provider with the `APP_CHECK_DEBUG_TOKEN` dart-define.

### 3.9 Family backend (D-030)

- **Client boundary.** Only `firestore_family_backend.dart` imports Auth and Firestore, and only `family_push.dart` imports Messaging. Everything else uses the `FamilyBackend` interface; tests use an in-memory fake.
- **Pairing.**
  1. Phone A makes a 32-byte base64url code and shows it in a QR as `swaiva://pair?c=<code>`.
  2. Firestore stores only the code's SHA-256, as `pair_invites/{hash}`. The hash is also the future pair id.
  3. Phone B joins in one transaction: it checks the invite exists, has not expired and is not its own, creates `pairs/{hash}` and deletes the invite.
  4. Each phone stores the other's name only in `family_pair`.
- **Unpairing.** Either phone deletes `pairs/{id}`. The other phone notices the document is gone and forgets the pair.
- **Alerts.** `AlertService.onReportSaved` runs these gates in order: `alerts_enabled`, `share_alerts` granted, paired, a document exists. Then `AlertBuilder` compares each value with the printed range and keeps up to 10 `{test, direction}` items. Test names must pass a shape check and `PayloadGuard`. The alert also carries `reportLabel` ("lab report") and a relative date. It expires after 7 days. A `send_log` row is written with provider `firebase`.
- **Inbox sync** runs on start-up, on resume, on a push and from the Family screen. Each alert is copied into `family_inbox`, then deleted from Firestore.
- **Backend** (`setup/`):
  - Firestore in `asia-south1`.
  - Rules: invites last at most 15 minutes; alerts are readable only by the recipient and expire within 8 days.
  - Index `alerts(to, createdAt)`.
  - TTL on `pair_invites.expiresAt` and `alerts.expireAt`.
  - Two Node 22 functions: `sendFamilyPush` sends "You have a new family update." with no health detail; `clearAlertsAfterUnpair` deletes a pair's alerts.
  - Install with `setup/setup.sh <project-id>`. Turning on the Remote Config flags is a manual step.

### 3.10 Security summary

- **At rest.** The database is encrypted with SQLCipher-family encryption and the files with AES-256-GCM. Both keys are kept in secure storage.
- **Before text is indexed or sent.** `PiiScrubber.scrubRawText` redacts emails, IDs (UHID, MRN…), Aadhaar numbers, Indian mobile numbers, PIN codes next to an address word, and name fields. `insertReportText` always scrubs, so only scrubbed text is searchable.
- **Before anything leaves the phone.** `PayloadGuard` runs on every Gemini call and on alert test names.
- **App lock** hides the screen. It does not replace encryption.

### 3.11 Theme

- Colours come only from `SwaivaColors` (`context.sw`), with dark and light variants (D-038).
- Contrast pairs are tested in `test/unit/theme/contrast_test.dart`.
- An architecture test bans `AppColors`, raw `Color(0x…)` outside an allow-list, and text smaller than 11 (D-040).

---

## 4. Privacy invariants and where they are enforced

| # | Invariant (CLAUDE.md) | Enforced by |
|---|---|---|
| 1 | Records never leave the phone; Gemini gets facts only; alerts value-free | `FactPromptBuilder`, `Fact.promptLine`, `CloudGateway`, `AlertBuilder` / `FamilyAlertContent` (no value field); DoD 4, `pairing_done_test.dart` |
| 2 | Consent off stops calls at once, queued ones too | consent re-check after the gateway queue and per stream piece; DoD 2 |
| 3 | `consents` is append-only | SQLite triggers `consents_no_update` / `consents_no_delete` |
| 4 | `send_log` holds no payload text | table has no payload column |
| 5 | Every query takes and filters by `profileId` | DAO signatures, `_assertDocsOwned` |
| 6 | Every number in an answer is in the facts | `GroundedAnswerer` + `NumberCheck`; only exception `GeneralAnswerer` (labelled) |
| 7 | Payload logging only in debug | `kDebugMode` guard; source-reading test |
| 8 | Allowed Firebase products only, imported in fixed places | `test/unit/architecture/firebase_boundary_test.dart` |
| 9 | Pair codes hashed, partner name local, alerts deleted on receipt/unpair/7 days, never called "encrypted" | `PairingService`, `FamilyLocalStore`, `syncInbox`, Cloud Function, TTL; pairing DoD test |

---

## 5. Legacy and unreachable code (checked by grep on `main`)

These parts are left over from the prototype. Know about them before relying on them.

- **`cloud_consent_logs` is never written in production.** `insertConsentLog` has no caller in `lib/`, so the "Privacy & audit history" screen (`AuditHistoryScreen`) always shows "No disclosures yet". The real record of cloud calls is the send log in Privacy Center.
- **`DisclosureModal`** (privacy_firewall widgets) is never shown from `lib/`.
- **"Go deeper with Cloud AI"** in `HealthChatMessage` never appears: nothing sets `onCloudEscalate`.
- **`GroundedQaService.answerQuestion`** is test-only; the app uses `streamQuestionResponse`. The prototype `LocalLlmService` path inside the service runs only when no answerer is passed, which the app never does.
- **`cloud_relay_client.dart`** (a Dio client to `relay.swaiva.internal`) and **`structured_extraction_service.dart`** are imported only by tests. The relay client is a network path outside `CloudGateway`, and no architecture test forbids it.
- **`DocumentVaultRepository.ingestDocument`** (the File-based variant) has no callers; imports use `ingestBytes`.
- **The global `appRouter`** is a fallback that `main` never uses.
- **The Gemma download progress** uses `LocalAiModelState.gemma4SizeBytes = 2,770,200,000`, while verification expects `2,588,147,712`. The Ask screen's "Simulate demo (0 MB)" writes a mock file to the model path. It never passes verification, but the legacy engine label checks only that the file exists.
- **Header comments that overstate.** The `keystore_provider.dart` header says "hardware-backed Keystore"; the code uses `flutter_secure_storage`. The DoD 5 test title says "all 160 prototype tests" but checks only that the files exist.

---

## 6. Testing and tooling

- `flutter analyze` must report no issues. `flutter test` runs 733 tests on 26 Nov 2026.
- **Test folders:**
  - `test/unit/<area>`: 17 areas, including `architecture`, `compliance` (no payments or paywall packages) and `theme`.
  - `test/widget`, `test/integration`.
  - `test/dod`: definition-of-done and pairing checks.
  - `test/benchmark`: the extraction golden benchmark and the draft-quality benchmark, with real and synthetic fixtures.
- `tool/extract_report_test.dart` runs the extractor on local report files. It is not part of `flutter test`: `SWAIVA_REPORT=<file|dir> flutter test tool/extract_report_test.dart`.
- **APKs:** `tool/build_apk.sh` builds a release arm64 APK into `dist/swaiva-<version>-build<N>-release-arm64.apk`; `tool/build_apk.sh debug` builds a debug APK for the x86_64 emulator.
- **Build-time defines:**
  - `SWAIVA_AI_PATH=cloud|ondevice`;
  - `APP_CHECK_DEBUG_TOKEN`.

  Firebase config files (`google-services.json`, `firebase_options.dart`) are git-ignored. Without them, the cloud features are off and everything else works.

---

## 7. Where to start reading

| To understand… | Read |
|---|---|
| start-up and wiring | `lib/main.dart`, `lib/app/app.dart`, `lib/app/router/app_shell.dart` |
| storage and schema | `lib/core/database/app_database.dart`, `migrations.dart`, `db_encryption.dart` |
| import and review | `lib/features/vault/presentation/document_ingestion_service.dart`, `lib/features/extraction/presentation/report_read_flow.dart`, `domain/draft_saver.dart` |
| Ask | `lib/features/qa/domain/ask_router.dart`, `grounded_qa_service.dart`, `lib/core/ai/grounding/grounded_answerer.dart` |
| AI choice and cloud | `lib/core/ai/writer/writer_selector.dart`, `lib/core/cloud/cloud_gateway.dart`, `payload_guard.dart` |
| consent | `lib/features/consent/`, `lib/features/privacy_center/presentation/cloud_privacy_section.dart` |
| family | `lib/features/family/domain/alert_service.dart`, `pairing_service.dart`, `setup/firestore.rules`, `setup/functions/index.js` |
| why it is this way | `docs/DECISIONS.md` (D-000 to D-048) |
