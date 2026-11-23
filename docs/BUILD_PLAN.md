# Swaiva — 2-day build plan (Phase 0)

Source of truth: `Swaiva — Technical spec for the 2-day build.pdf` (23 Nov 2026), referred to below as **SPEC**.
Status: **all 11 milestones done** (23 Nov 2026). Phase 0 approved with defaults O2–O5, P1–P5. See "Definition of done" and "Open items" at the end.

## Progress

| # | Milestone | Status | Tests (total) | Notes |
|---|---|---|---|---|
| 0 | Plan + baseline import | done | 160 | |
| 1 | Firebase wiring (firebase_ai, App Check, Remote Config) | done | 177 | Debug APK builds without `google-services.json`. You still need to create the Firebase project and register the debug token (README). |
| 2 | Migration + DB encryption + profile-scoped DAOs | done | 213 | `user_version` 0→2; existing rows → profile 1; DB encrypted in place (sqlite3mc). FK/ADD COLUMN bug found by test (D-008). |
| 3 | Profile switcher, Add a parent | done | 220 | Switcher chips on Home; Add a parent sheet creates profile 2 and switches; active profile persisted; `profiles.display_name` is the name source (legacy setting synced, D-011). |
| 4 | AnswerWriter, device check, fallback | done | 276 | `AnswerWriter` + `OnDeviceWriter` (Gemma/LiteRT-LM) + `CloudWriter` → `CloudGateway` (only `firebase_ai` importer); `PayloadGuard`; `ConsentRepository`; device check; selector with fallback; minSdk 30; arm64 release. Gemma never run on a real phone yet (no device here). |
| 5 | Consent notice, Privacy Center | done | 286 | One-screen notice per purpose (data sent, purpose, provider, how to turn off); parent variant: hand-over + "<name>: I agree"; Privacy Center: 3 switches per active profile, cloud status, fictional-data banner, send log (counts only). Real Gemma download + import fixed (was simulated). |
| 6 | Cloud extraction + manual entry | done | 302 | Everyday phones: read_report on → scrubbed, date-free OCR text to Gemini with JSON schema → rows shown in `DraftReviewScreen` before saving; off → manual entry. Flagships keep on-device extraction (D-020). Values not printed in the text are dropped. |
| 7 | Fact ids, citation swap, number check | done | 322 | `GroundedAnswerer` shared by both writers: facts with ids (+ Dart-computed changes) → writer → number check / known ids / ≥1 citation → swap ids for report name + date, else template answer. Wired into Ask value questions; explain notice before first cloud answer. Test proves same cited answer on both paths. |
| 8 | FTS5 `report_text`, router | done | 330 | Migration v3: `report_text(report_id, profile_id, body)` FTS5; prototype `ocr_fts` rows scrubbed into it, then dropped. Every save path writes scrubbed text (DAO scrubs). `AskRouter`: value questions → SQL tools, open questions → FTS → facts of matching reports → same write-and-check. |
| 9 | Visit brief PDF + share | done | 336 | Brief stays an SQL template (+ profile name); "Suggest doctor questions with AI" adds ≤3 checked, cited questions (Gemma on flagship; Gemini only with visit_brief consent); PDF shared via share_plus 12.0.2. Prototype's simulated "Cloud AI" buttons removed (D-025). |
| 10 | Demo data | done | 346 | `DemoSeed`: fictional labs only; You: glucose 88/91/86, vitamin D low→ok, cholesterol; Parent "Amma": fasting glucose 95 → 104 → 110, HbA1c rising, fatty liver note, metformin. Dates relative to today; one-page PDFs in the vault; report text indexed. |
| 11 | Tests, release builds | done | 353 | DoD test file; release APK `flutter build apk --release --target-platform android-arm64` → 88.8 MB (`dist/swaiva-release-arm64.apk`); no payload log string in release code. Not installed on phones (none here). |

**Build machine note:** the disk had ~2.3 GB free during milestone 1 1.4 GB after milestone 2, and dropped to 541 MB during the milestone 4 APK build (cleared `build/` after each build), and the first Gradle build failed with "No space left on device". Release builds and the 2.58 GB Gemma file need more room.

---

## 1. What exists today (the prototype)

The prototype came from `~/Code/swaiva-app` (commit `43625ec`) and is now imported into this repo as the baseline commit (see Q0). Paths below are relative to this folder.

| Area | Where | Notes |
|---|---|---|
| Entry / DI | `lib/main.dart`, `lib/features/vault/presentation/vault_providers.dart` | Riverpod 2 (`flutter_riverpod ^2.6.1`, hand-written providers, no codegen). `databaseProvider` overridden in `main`. |
| Routing | `lib/app/router/app_router.dart`, `app_shell.dart` | go_router 14, shell with tabs (timeline, trends, ask, privacy…) |
| Database | `lib/core/database/app_database.dart` | Raw `package:sqlite3` 3.5.2, one class with all DAOs. Schema via `CREATE TABLE IF NOT EXISTS`, **no `user_version` / migrations**. Tables: `documents`, `observations`, `medications`, `clinical_events`, `cloud_consent_logs`, `ocr_fts` (FTS5: doc_id, page_num, raw_text), `chat_messages`, `app_settings`. |
| DB encryption | — | **None.** `sqlite3.open(path)` with no key/cipher. ADR-003 in `docs/TECHNICAL_DECISIONS.md` says Drift + SQLCipher, but it was never implemented. (See Q2.) |
| File encryption | `lib/core/security/encrypted_vault.dart`, `keystore_provider.dart` | AES-256-GCM per file (`cryptography`), 32-byte master key in `flutter_secure_storage` (`swaiva_master_key`). Works. |
| PII scrub | `lib/core/security/pii_scrubber.dart` | Regex: phone (+91), Aadhaar, UHID/MRN, email, PIN, name fields. `buildMinimizedPayload` **puts absolute dates** (`yyyy-mm-dd`) in payloads — must not be reused for Gemini. |
| OCR + extraction | `lib/core/ai/local_document_extractor.dart`, `structured_extraction_service.dart`, `core/normalizer/*` | ML Kit OCR + deterministic regex/dictionary extraction (no LLM). Saves observations **immediately**, then `ReviewScreen` edits saved rows. Raw (unscrubbed) OCR text goes into `ocr_fts`. |
| Trend maths | `lib/features/trends/domain/trend_calculator.dart` | Pure Dart. Untouched. |
| Ask router | `lib/features/qa/domain/qa_tool_dispatcher.dart` | Rule-based: out-of-range → recent report → test history (dictionary match, last N). Returns `QaToolResult` with `CitedFact`s. |
| Grounded QA | `lib/features/qa/domain/grounded_qa_service.dart` (1142 lines) | Intent rules, tool dispatch, FTS fallback (`searchOcrFts`), builds `CitedFact` list in code. Writer = `LocalLlmService`. No `[fN]` ids, no number check. |
| On-device LLM | `lib/core/ai/local_llm_service.dart`, `local_ai_model_manager.dart` | `flutter_edge_ai 2.7.1` + `flutter_edge_ai_builtin_ai 0.4.3` (Gemini Nano via AICore). Gemma model is downloaded (HF `litert-community/gemma-4-E2B-it-litert-lm`, 2.58 GB) but **the "Gemma" path is a Dart template that never runs the model** — `flutter_edge_ai_litertlm` is not a dependency. |
| Cloud | `lib/core/ai/cloud_relay_client.dart` | Dio client to `relay.swaiva.internal` — **not used by any app code**, only by `privacy_firewall_test.dart`. |
| Privacy UI | `features/privacy_firewall/presentation/*` | Privacy vault center, disclosure modal, audit history over `cloud_consent_logs`. |
| Visit brief | `features/appointment_prep/domain/visit_brief_service.dart` | `pdf` builds A4 brief; UI prints via `Printing.layoutPdf` in `ask_prep_screen.dart`. |
| Demo data | `DocumentVaultRepository.seedDemoData()` | Single person. |
| Android | `android/app/build.gradle.kts` | `minSdk = 29`, `compileSdk = 37`, no ABI filter. |
| Tests | `test/{unit,widget,integration,benchmark}`, 28 files | **Baseline: `flutter test` → 160 passed, 0 failed (21 s).** |

---

## 2. Spec items → files

Paths are relative to the app root. New feature areas are feature-first (`data/domain/presentation`).

### Day 1

| # | Spec item | Add | Change |
|---|---|---|---|
| 1 | Firebase AI Logic + App Check (debug provider) | `lib/core/firebase/firebase_bootstrap.dart` (init, tolerant of missing config → cloud disabled), `android/app/google-services.json` (git-ignored, not committed) | `pubspec.yaml`, `main.dart`, `android/settings.gradle.kts`, `android/app/build.gradle.kts` (google-services plugin), `.gitignore`, `README.md` |
| 2 | Migration: `profiles`, `consents`, `send_log`; existing rows → profile 1 | `lib/core/database/migrations.dart` (versioned steps on `PRAGMA user_version`), `models/profile.dart`, `models/consent_record.dart`, `models/send_log_entry.dart` | `app_database.dart` (call migrator; every DAO method takes `required int profileId`) |
| 3 | Profile switcher on Home; "Add a parent" → profile 2 | `features/profiles/{data/profile_repository.dart, domain/profile.dart, presentation/profile_switcher.dart, add_parent_sheet.dart, active_profile_provider.dart}` | `home_screen.dart`, `timeline_screen.dart`, `trends_screen.dart`, `ask_prep_screen.dart`, `vault_providers.dart`, `chat_providers.dart` (all read `activeProfileIdProvider`) |
| 4 | `AnswerWriter`, `OnDeviceWriter`, `CloudWriter`, device check, fallback | `lib/core/ai/writer/{answer_writer.dart, on_device_writer.dart, cloud_writer.dart, writer_selector.dart, device_check.dart}`, `lib/core/cloud/cloud_gateway.dart` (only importer of `firebase_ai`) | `chat_providers.dart`, `grounded_qa_service.dart` (writer injected instead of `LocalLlmService`) |
| 5 | Consent notice per purpose incl. parent "I agree"; Privacy Center switches + send log | `features/consent/{data/consent_repository.dart, domain/purpose.dart, consent_gate.dart, presentation/consent_notice_sheet.dart}`, `features/privacy_center/presentation/{privacy_center_screen.dart, send_log_list.dart}` | `app_router.dart`, `app_shell.dart` (route), existing `privacy_vault_center_screen.dart` links to the new section |
| 6 | Cloud extraction (scrubbed OCR → Gemini, JSON schema) → review screen; manual entry if `read_report` off | `features/extraction/domain/cloud_extractor.dart`, `features/extraction/domain/extraction_schema.dart`, `features/extraction/presentation/manual_entry_rows.dart` | `document_ingestion_service.dart` (branch on writer path + consent), `review_screen.dart` (accept unsaved rows; save on confirm) |

### Day 2

| # | Spec item | Add | Change |
|---|---|---|---|
| 7 | Fact ids, citation swap, number check on both writers | `lib/core/ai/grounding/{fact.dart, fact_prompt_builder.dart, citation_swapper.dart, number_check.dart, template_answer.dart, relative_date.dart}` — shared by both writers | `grounded_qa_service.dart` (facts → writer → check → swap) |
| 8 | FTS5 `report_text` filled on save; router sends open questions to it | `report_text` in migration; `features/qa/data/report_text_search.dart` | `local_document_extractor.dart` / save path writes **scrubbed** text to `report_text`; `qa_tool_dispatcher.dart` + `grounded_qa_service.dart` route open questions to `report_text` |
| 9 | Visit brief PDF + share sheet; ≤3 AI doctor questions only with `visit_brief` | `features/visit_brief/{domain/visit_brief_builder.dart, domain/doctor_questions.dart, presentation/visit_brief_screen.dart}` | `visit_brief_service.dart` (profile-scoped SQL, AI questions slot), `ask_prep_screen.dart` (Share via `share_plus` instead of print) |
| 10 | Fictional demo data, both profiles; parent fasting glucose 95 → 104 → 110 | `lib/features/demo/demo_seed.dart` | `document_vault_repository.dart` (`seedDemoData` delegates) |
| 11 | Tests, then release builds | see §6 | — |
| opt | WhatsApp share-in, reminders | already has `receive_sharing_intent`; only wire profile id | last priority, drop first |

---

## 3. Database migration plan

**Mechanism.** Add `PRAGMA user_version`. Today's DBs report `0`. The migrator runs each step in its own `BEGIN IMMEDIATE … COMMIT`, bumps `user_version` inside the transaction, and rolls back on any error (the app then keeps the old schema and logs, never wipes). Fresh installs run the same steps from 0, so there is one code path.

**v1 — profiles & consent**
```sql
CREATE TABLE profiles (
  id INTEGER PRIMARY KEY,                 -- 1 = self, 2 = parent
  display_name TEXT NOT NULL,
  relation TEXT NOT NULL CHECK (relation IN ('self','parent')),
  created_at INTEGER NOT NULL
);
INSERT INTO profiles (id, display_name, relation, created_at) VALUES (1, 'You', 'self', :now);

CREATE TABLE consents (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  profile_id INTEGER NOT NULL REFERENCES profiles(id),
  purpose TEXT NOT NULL CHECK (purpose IN ('read_report','explain','visit_brief')),
  granted INTEGER NOT NULL CHECK (granted IN (0,1)),
  notice_version TEXT NOT NULL,
  changed_at INTEGER NOT NULL
);
CREATE INDEX idx_consents_latest ON consents(profile_id, purpose, id DESC);
-- append-only: no UPDATE/DELETE allowed
CREATE TRIGGER consents_no_update BEFORE UPDATE ON consents BEGIN SELECT RAISE(ABORT,'consents is append-only'); END;
CREATE TRIGGER consents_no_delete BEFORE DELETE ON consents BEGIN SELECT RAISE(ABORT,'consents is append-only'); END;

CREATE TABLE send_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  profile_id INTEGER NOT NULL REFERENCES profiles(id),
  purpose TEXT NOT NULL,
  provider TEXT NOT NULL,
  model TEXT NOT NULL,
  fact_count INTEGER NOT NULL,
  chars_sent INTEGER NOT NULL,
  sent_at INTEGER NOT NULL
);   -- deliberately no text column
```
(Vault wipe will drop and recreate `consents` to get past the triggers.)

**v2 — `profile_id` on existing tables**
```sql
ALTER TABLE documents       ADD COLUMN profile_id INTEGER NOT NULL DEFAULT 1 REFERENCES profiles(id);
ALTER TABLE observations    ADD COLUMN profile_id INTEGER NOT NULL DEFAULT 1 REFERENCES profiles(id);
ALTER TABLE medications     ADD COLUMN profile_id INTEGER NOT NULL DEFAULT 1 REFERENCES profiles(id);
ALTER TABLE clinical_events ADD COLUMN profile_id INTEGER NOT NULL DEFAULT 1 REFERENCES profiles(id);
ALTER TABLE chat_messages   ADD COLUMN profile_id INTEGER NOT NULL DEFAULT 1 REFERENCES profiles(id);
CREATE INDEX idx_docs_profile ON documents(profile_id, report_date DESC);
CREATE INDEX idx_obs_profile_code_date ON observations(profile_id, canonical_code, observed_at DESC);
```
`ADD COLUMN … DEFAULT 1` moves every existing row to profile 1 in one metadata-only step (no row rewrite). Add `user_edited`-equivalent: `observations.is_user_verified` already exists.

**v3 — `report_text` FTS5 (milestone 8)**
```sql
CREATE VIRTUAL TABLE report_text USING fts5(report_id UNINDEXED, profile_id UNINDEXED, body);
INSERT INTO report_text (report_id, profile_id, body)
  SELECT doc_id, 1, raw_text FROM ocr_fts;   -- then scrubbed in Dart, row by row, inside the same transaction
DROP TABLE ocr_fts;
```
Existing `ocr_fts` text is unscrubbed, so the migration runs each row through `PiiScrubber.scrubRawText` before it lands in `report_text`, then drops `ocr_fts`. FTS queries always add `AND profile_id = ?`.

**Table names.** SPEC names `reports` / `results`; the prototype has `documents` / `observations` with the same data. See Q1. My default is to keep the existing names (with the column mapping documented below) rather than rename tables that 26k lines and 160 tests depend on.

| SPEC `reports` | existing `documents` | SPEC `results` | existing `observations` |
|---|---|---|---|
| title | title | test_code | canonical_code |
| lab_name | provider_name | test_name_raw | raw_test_name |
| report_date | report_date | value / unit | value_numeric (+ value_text) / unit |
| file_path | encrypted_file_path | ref_low / ref_high / ref_text | ref_range_low / ref_range_high / ref_range_raw |
| created_at | imported_at | confidence / user_edited | confidence / is_user_verified |

**Keeping the existing DB safe.**
1. Before the first migration, copy `swaiva_vault.db` → `swaiva_vault.db.pre-v1.bak` (app-private dir), delete it after a successful open on the next launch.
2. Steps are transactional and idempotent-checked (`PRAGMA table_info` before each `ADD COLUMN`).
3. A migration test opens a fixture DB created with today's schema and rows, runs the migrator, and asserts row counts, `profile_id = 1` everywhere, FTS rows scrubbed, and `user_version = 3`.
4. If Q2 = "encrypt": encryption happens **after** the schema migration, as its own step: open with SQLite3MultipleCiphers, `PRAGMA rekey = <key from flutter_secure_storage>` on the plaintext file (in-place encryption), verify by reopening with the key, then delete the backup. Key: a new 32-byte random secret under alias `swaiva_db_key` in the existing `flutter_secure_storage` instance (separate from the file-vault key, so rotating one does not break the other).

**Profile scoping in code.** Every `AppDatabase` read/write method gets `required int profileId` and an `AND profile_id = ?` clause. Joins filter on both tables. A unit test reflects over a fixed list of query methods and runs each against a DB holding data for both profiles, asserting zero leakage (invariant 5).

---

## 4. Packages

All exact pins (no carets) for new additions. Existing packages are not upgraded.

| Package | Pin | Why / note |
|---|---|---|
| `firebase_core` | `5.2.0` | required by firebase_ai |
| `firebase_ai` | `5.2.0` | Gemini via Firebase AI Logic. Pulls `firebase_auth` **transitively**; we never call it (no accounts). |
| `firebase_app_check` | `0.5.2` | Play Integrity in release, debug provider in debug |
| `firebase_remote_config` | `7.1.0` | model name + cloud kill switch (O1 confirmed) |
| `flutter_edge_ai` | `2.7.1` (already) → pin exact | |
| `flutter_edge_ai_litertlm` | `1.21.0` | requires `flutter_edge_ai >=2.7.0 <2.8.0`. These packages version independently, so "one version" = the 20 Nov 2026 release train, all exact-pinned. |
| `flutter_edge_ai_builtin_ai` | `0.4.3` (already) → pin exact | same release train |
| `device_info_plus` | `13.3.0` | `sdkInt`, `supportedAbis`, `physicalRamSize` |
| `share_plus` | `13.3.1` | visit brief share sheet |
| `image_picker` | `1.2.4` | SPEC import list (camera/gallery photo) |
| `sqlite3` | stay `3.5.2` | already bundles SQLite with FTS5 via build hooks. If Q2 = encrypt: switch the hook to `source: sqlite3mc` under `hooks: user_defines: sqlite3:` in `pubspec.yaml` (no version change). |
| `sqlite3_flutter_libs` | **not added** | It is end-of-life for sqlite3 3.x (`0.6.0+eol`); bundling is built into `sqlite3` 3.x. Adding it would do nothing or conflict. Recorded as a deviation from SPEC's stack table. |

Not added: `flutter_edge_ai_rag` (prototype has no working vectors, so SPEC says drop), anything Firestore/RTDB/Analytics/Crashlytics/Messaging.
Android: `minSdk 29 → 30`; `ndk { abiFilters += "arm64-v8a" }` for release (see O3 — this drops 32-bit everyday phones).

I'll run `flutter pub get` after adding and report if anything forces an upgrade of an existing package before going further.

---

## 5. Key designs

### CloudGateway (only importer of `firebase_ai`)
```
Future<CloudResult> send(CloudRequest req) // req: purpose, profileId, question?, facts / scrubbedText
  1. consentGate.require(req.profileId, req.purpose)          → throws ConsentDenied
  2. payload = PayloadBuilder.fromFacts(req)                   → only test,value,unit,range,relative date
  3. PayloadGuard.verify(payload)                              → throws on names, phones, Aadhaar/UHID/IDs, absolute dates, emails
  4. consentGate.require(...) again, then model.generateContent(payload)   (re-check closes the queue race)
  5. sendLog.insert(profileId, purpose, provider:'google', model, factCount, charsSent, sentAt)
  if (kDebugMode) debugPrint(payload)                          // tree-shaken from release
```
Invariant 2 (switch off stops queued calls): the gateway serialises calls through a queue; `ConsentRepository` exposes a revocation stream, and each queued call re-checks consent right before the network call (step 4), so a call queued before the switch flip is dropped. A test flips the switch while a call is queued and asserts the fake model was never invoked and no `send_log` row exists.
An architecture test greps `lib/` and fails if any file other than `cloud_gateway.dart` imports `package:firebase_ai`.

### Shared grounding (both writers)
`facts → FactPromptBuilder ([f1] fasting glucose 110 mg/dL, range 70–100, 3 months ago) → writer.write(question, facts) → NumberCheck(reply, facts) → CitationSwapper([f1] → "Lab name · 12 Aug 2026") → or TemplateAnswer(facts)`. The writers only turn a prompt into text; nothing else lives in them.
Number check: extract every number token from the reply (incl. decimals, ranges like `70–100`, ignoring `[fN]` ids), each must equal a number present in the fact strings; otherwise template answer.

### Device check (default, see O3)
Flagship ⇔ Android `sdkInt ≥ 30` **and** `supportedAbis` contains `arm64-v8a` **and** `physicalRamSize ≥ 8 GB` **and** the Gemma file exists and passes its SHA-256 check. Otherwise CloudWriter. On flagship, if the Gemma model fails to load or throws during load, mark `onDeviceUnavailable` for the session and fall back to CloudWriter (subject to consent; with `explain` off → template answer).

---

## 6. Tests to add (per milestone, run with `flutter analyze && flutter test`)

- `migration_test` (fixture from today's schema → v3), `profile_isolation_test` (every query, every FTS search, visit brief)
- `consent_repository_test` (append-only, triggers, latest-wins, parent needs parent's own agree), `consent_gating_test` (incl. queued call dropped)
- `cloud_gateway_test` (order of steps, log row fields, no payload column, fake model), `payload_guard_test` (names/phones/Aadhaar/UHID/emails/`12/08/2026`/`2026-08-12`/`12 Aug 2026` rejected; relative dates accepted)
- `router_test` (last/trend/changed/compare/test name → SQL; open → FTS), `number_check_test`, `citation_swapper_test`, `template_answer_test`, `relative_date_test`
- `writer_selector_test` (flagship / everyday / model load failure → cloud)
- `architecture_test` (only gateway imports firebase_ai; no `print`/payload logging outside `kDebugMode`)
- widget: profile switcher, add-parent sheet, consent notice (self + parent variant), privacy center, review screen with unsaved/manual rows, visit brief screen
- existing 160 tests stay green; when a DAO gains `profileId`, existing tests get the extra argument only — no behavioural edits.

Release builds: `flutter build apk --release --target-platform android-arm64` (I can build; you install on the flagship + everyday phone since I have no devices).

---

## 7. Questions / open points

Resolved (23 Nov 2026):
- **Q0. Where to build → this folder, as a new project.** The prototype's committed snapshot (`swaiva-app@43625ec`, via `git archive`) was copied here into a fresh git repo; commit `chore: import Swaiva prototype baseline` is the untouched prototype + SPEC PDF. Package name stays `swaiva_app` (tests import it). Baseline re-run here: **160 passed, 0 failed**; `flutter analyze`: 1 pre-existing warning (`test/widget/onboarding_screen_test.dart:116`), fixed in milestone 1.
- **Q1. Table names → keep** `documents`/`observations` + `profile_id`, with the mapping table in §3.
- **Q2. DB encryption → encrypt now** with SQLite3MultipleCiphers, in-place for existing DBs (§3 step 4).
- **O1. Gemini model → `gemini-2.5-flash`** compiled default, Remote Config keys `gemini_model` and `cloud_enabled` (adds `firebase_remote_config 7.1.0`).

Open points from your brief (my defaults; confirm or change):
- **O2. API tier.** Default: Gemini Developer API via AI Logic for development. Note: on the Developer API's unpaid tier Google may use prompts to improve products; the paid tier / Agent Platform (Vertex) does not. The app ships with fictional demo data only, and a hard-coded `kFictionalDataOnly` banner in the Privacy Center until you confirm the terms.
- **O3. Flagship rule.** Default: SDK ≥ 30, arm64-v8a, RAM ≥ 8 GB, model file present + verified. Also: the APK will be arm64-only — OK to drop 32-bit everyday phones?
- **O4. Relative date.** Default: coarse words computed in Dart — `today`, `N days ago` (<14 d), `N weeks ago` (<8 w), `N months ago` (<24 mo), `N years ago`. The number check counts these numbers as allowed facts.
- **O5. Gemma file hosting.** Today it downloads from Hugging Face (`litert-community/gemma-4-E2B-it-litert-lm`). Default: keep that public URL, add a pinned SHA-256 check, URL overridable via Remote Config. Alternative: copy the file to Firebase Storage. Note HF may require accepting the Gemma terms (gated repo) — have you checked the URL downloads without a login?

Smaller product calls (defaults I'll use unless you say otherwise):
- **P1.** Does `visit_brief` consent also gate on-device (Gemma) doctor questions? Default: no — switches gate **cloud** calls only; on flagship the questions are always generated locally.
- **P2.** Gemini Nano (built-in AI) stays out of the writer selection; flagship = Gemma only. The Nano code remains, unused by the new path.
- **P3.** On-device extraction stays as it is (saves, then review). Cloud extraction and manual entry show rows in the review screen **before** saving, per SPEC flow 1.
- **P4.** The unused `CloudRelayClient` stays in the tree (its test keeps passing) but nothing in `lib/` may call it; architecture test enforces this.
- **P5.** Parent consent: the notice for profile 2 shows "Please hand the phone to <parent name>" and an "I agree" button labelled for the parent; the consent row is written for profile 2 only. Self and parent consents are fully independent.


---

## Definition of done (verified 23 Nov 2026)

Commands: `flutter analyze` → *No issues found*; `flutter test` → **353 passed, 0 failed** (baseline 160); `flutter build apk --release --target-platform android-arm64` → built, 88.8 MB.

| Done when | Evidence |
|---|---|
| Same question gets a cited, correct answer on both phones | `test/dod/definition_of_done_test.dart` "DoD 1" (Gemma and Gemini paths give identical cited text on demo data); `test/unit/ai/grounding_test.dart` "DoD: same question, same cited answer on both phones" (identical prompt to both writers). Writers are fakes: Gemma never ran on a phone and Gemini was never called (no Firebase project/devices here). |
| Turning a switch off stops cloud calls, and the log shows each call | "DoD 2"; `cloud_gateway_test.dart` "turning a switch off drops a call that is already queued"; `consent_privacy_center_test.dart` (switch off → new row, log lists calls with counts only). |
| Parent's data never appears in the user's answers | "DoD 3" (8 questions on demo data, none show 95/104/110, the parent's lab or report text); `profile_isolation_test.dart` (every DAO, FTS, QA tools, visit brief); `ask_router_and_fts_test.dart`; `doctor_questions_test.dart`. |
| No absolute date, name or ID in any payload sent to Gemini | "DoD 4": 20+ real payloads across explain, visit_brief and read_report for both profiles, with identifiers planted in questions and OCR text; every payload passes `PayloadGuard` and contains no profile name, phone, document id, report date (3 formats) or any 20xx year. Debug builds print payloads (`adb logcat \| grep CloudGateway`); release has none (string absent from `libapp.so`). |
| All existing tests still pass | All 28 prototype test files still run and pass (DoD 5 checks they exist). Changes to them: added `profileId: 1` arguments, and `local_llm_service_test` now creates the documents its FTS rows belong to (D-009). |

## Open items

1. **Firebase project and App Check debug token** — create the project, add `android/app/google-services.json`, enable AI Logic + App Check, register the debug token (README). Until then the cloud path reports "not configured" and answers use Gemma or the template.
2. **Gemini data-use terms (O2)** — confirm the tier before any real report; the Privacy Center shows a fictional-data banner (`kFictionalDataOnly`).
3. **Device testing** — install `dist/swaiva-release-arm64.apk` on one flagship (8 GB+, Android 11+) and one everyday phone; download Gemma from Privacy Center on the flagship. Gemma via LiteRT-LM and the real Gemini call are untested on hardware.
4. **Leftover non-arm64 libraries in the release APK** — `armeabi-v7a`/`x86_64` copies of three plugin libraries (`libdartjni`, `libdatastore_shared_counter`, `libmlkit_google_ocr_pipeline`) are still packaged, so a 32-bit-only phone could install and then crash. Fix (not applied; could not rebuild for lack of disk space): in `android/app/build.gradle.kts` add `packaging { jniLibs { excludes += listOf("lib/armeabi-v7a/**", "lib/x86_64/**", "lib/x86/**") } }` scoped to release, or ship an app bundle.
5. **Release signing** — release still uses the debug signing config inherited from the prototype.
6. **Disk space** — about 1 GB free on this Mac; release builds need ~1.5 GB.
7. **Optional items not built** — WhatsApp share-in exists from the prototype and was only wired to the new import flow; reminders were not built (spec: drop first).
