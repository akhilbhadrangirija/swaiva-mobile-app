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

## D-012 `device_info_plus` pinned to 12.4.0, not 13.x
`device_info_plus` 13.x requires `win32 ^6`, but the existing `file_picker 8.3.7` requires `win32 ^5`. Upgrading `file_picker` (8 → 13) would be an unrelated major upgrade, so `device_info_plus 12.4.0` (the last version on `win32 ^5`) is used. It has everything the device check needs: `version.sdkInt`, `supportedAbis`, `physicalRamSize` (MB).

## D-013 Gemma model file (O5, accepted default)
Kept the prototype's Hugging Face URL (public, not gated; verified it redirects to the CDN without a login). Pinned size `2588147712` and SHA-256 `181938…9a63c` from the HF API. After download the file is hashed in a background isolate; a mismatch deletes it. A marker file (`<model>.sha256ok`) lets the device check confirm "verified" without re-hashing 2.5 GB at every start. The Remote Config URL override from O5 was not built (no need found); the URL is a constant.

## D-014 Flagship rule (O3, accepted default)
`sdkInt >= 30 && supportedAbis contains arm64-v8a && physicalRamSize >= 7168 MB && model verified`. Android reports usable RAM, so 8 GB phones show ~7.2–7.7 GB; 7 GiB is the threshold. Release APKs are arm64-only (`abiFilters`), so 32-bit-only phones cannot install them; debug builds keep all ABIs for emulators. `minSdk` raised 29 → 30 (litertlm requirement).

## D-015 Writers, gateway and fallback
- `FactPromptBuilder` builds one prompt for both writers; for the cloud path that prompt (with the question de-identified) is the entire payload. A test asserts both writers receive identical text.
- `CloudGateway` order per call: availability + kill switch + consent → payload from facts / scrubbed text → `PayloadGuard` → wait in a single queue → **re-check consent** → call → `send_log`. The re-check after the queue is what stops calls queued before a switch was turned off.
- A call is logged in `finally` once the request has been handed to the client: data left the phone even if the reply failed. A call blocked before that (consent, guard) is not logged because nothing was sent.
- The gateway prints the payload only inside `if (kDebugMode)`; a test reads the source to ensure it stays there and that no other file logs payloads.
- Fallback: if Gemma fails to load or generate, the selector marks on-device unavailable for the session and uses the cloud writer, still subject to consent. Cloud errors propagate so the caller can show the template answer (milestone 7).
- Consent for the parent's profile throws `ParentAgreementRequired` unless the parent's own agreement is recorded (enforced in `ConsentRepository`, not only in the UI). Consents given to an older notice version count as not given.

## D-016 Payload guard rules
Rejects: numeric dates (same separator twice, so ranges like `3.5-10.5` pass), dates with month names, month+year, "in/since/on <year>", emails, Indian mobiles and `+cc` phone numbers, 12-digit Aadhaar-like numbers, UUIDs, runs of 8+ digits, ID keywords followed by a value (UHID, MRN, ABHA, patient ID, sample/lab no, …), "patient name" fields, honorific + capitalised name (Dr Rao), and the phone's own profile display names (generic labels like "Amma" excepted). The rejection carries the rule name only, never the matched text. Strict by design: a false positive only means the template answer is shown. Questions are de-identified first (`PiiScrubber`, date redaction, profile names → "the person", honorific names → "a doctor"). OCR text for extraction is scrubbed again and its dates replaced with `[DATE]`; the report date is detected on the phone.

## D-017 Relative dates (O4, accepted default)
`today`, `1 day ago`, `N days ago` (<14 d), `N weeks ago` (<8 w), `N months ago` (<24 mo), `N years ago`; future dates read `today`. Calendar-day based so the same report reads the same all day.

## D-018 Consent UX
- The notice is shown before the first cloud call for a purpose (`ensureCloudConsent`) and whenever a switch is turned on. "Not now" stores a decline row, so the notice doesn't reappear on every question; the switch in Privacy Center turns it on later (through the notice again).
- Turning a switch off writes a revoke row immediately; the gateway's re-check after its queue stops already-queued calls.
- Parent variant: a hand-over panel ("Please hand the phone to <name>…") and the button reads "<name>: I agree". The tap records the parent's consent with `agreedBySubject: true`; `ConsentRepository` refuses a parent grant without it.
- Switches and send log follow the active profile; the parent's log never shows on the user's profile.
- `kFictionalDataOnly` banner in Privacy Center until the Gemini terms are confirmed (O2).

## D-019 Prototype's simulated Gemma download
The prototype's "Download Gemma 4" button called `startDownload(simulateForTest: true)`, so no real model ever arrived and the on-device path could not run. The button now downloads the real file; an "Import .litertlm file" button was added; both pass the pinned SHA-256 check (D-013). Existing tests that use `simulateForTest` directly still pass.

## D-020 Which phones use cloud extraction (spec flow 1, literal reading)
- Flagship (device check, or `SWAIVA_AI_PATH=ondevice`): the prototype's on-device extraction, unchanged ("on-device extraction stays as it is").
- Everyday phone, `read_report` on and cloud ready: ML Kit OCR on the phone → `PiiScrubber` → dates replaced with `[DATE]` → Gemini with a JSON schema → rows shown in the review screen; **nothing is saved until "Save"**.
- Everyday phone, `read_report` off, declined, or cloud unavailable: manual entry in the same review screen.
This means everyday phones no longer run the prototype's regex extractor on import. If you prefer, its rows could pre-fill the manual-entry screen (nothing would be sent) — a small change in `ReportReadFlow`.
- Import from the file picker, the scanner and share-in all use this flow; the timeline's and provenance viewer's manual "Extract facts" actions still run the on-device extractor.
- The review screen for unsaved rows is a new `DraftReviewScreen` (the prototype's `ReviewScreen` edits one already-saved observation). The report date comes from on-device detection, editable by the user.

## D-021 Extraction safety
- Gemini rows whose value is not printed in the scrubbed text are dropped before review (no invented values).
- Abnormal flags are computed in Dart from the printed range; saved rows are marked user-verified.
- The FTS text for these reports is scrubbed before indexing.
- `PayloadGuard` rejects a "patient name" field only when its value was not redacted; scrubbed OCR keeps the label followed by `[NAME_REDACTED]`, which is fine (found by the flow test).

## D-022 Write-and-check pipeline
- `GroundedAnswerer` is the one place where a writer's reply is accepted. Checks, in order: non-empty, at least one `[fN]` citation, every cited id was given, every number appears in a fact line. Any failure, or any writer error (consent off/not answered, not configured, guard refusal, network), returns `TemplateAnswer` built from the facts, attributed to the deterministic engine.
- Numbers in relative dates ("6 months ago") count as fact numbers (O4). This lets a coincidental number pass; accepted because the same number is in the facts the user can see.
- Changes between reports are computed in Dart (`FactBuilder`) and given to the writer as their own facts, cited as "calculated from your last 2 reports". Facts are newest first, at most 8 readings.
- Citations are swapped on the phone to "<report title>, <d MMM yyyy>"; the writer never sees titles or dates.
- `GroundedQaService` takes the answerer as an optional dependency; the app provider always passes it. Existing tests that construct the service without it keep the prototype's path.
- Ask shows the `explain` notice before the first question on everyday phones, only when the cloud is configured and enabled; declining still answers (template).

## D-023 report_text and the router
- `report_text` is FTS5 with `report_id` and `profile_id` UNINDEXED; every query adds `profile_id = ?` and orders by `rank` (bm25). Free text becomes an OR of keyword prefixes with stop words removed.
- `insertReportText` scrubs the body itself, so every save path (on-device extraction, cloud/manual review, migration) indexes scrubbed text only. The prototype's `insertOcrFts` / `searchOcrFts` names remain as thin wrappers so existing callers and tests keep working.
- `AskRouter` is a plain rule set: a known test name or value words (last, latest, trend, changed, compare, vs, history, values, out of range, …) → SQL tools; everything else → FTS. A value question that no SQL tool can answer also falls through to FTS.
- Open questions answer from the **test results** of the matching reports. The report text itself is never sent to a writer: the cloud receives facts only. If matching reports have no results, the app lists the report titles locally without calling any writer.

## D-024 Visit brief AI questions
- The brief remains the prototype's SQL-filled template, including its deterministic "prepared questions". AI questions are a separate section ("Suggested by AI · from these results"), at most 3, on screen and in the PDF.
- Facts = out-of-range results plus the readings behind out-of-range trends, for the active profile only. Each AI line must pass the same checks as answers (citation, known ids, numbers in facts) and is cited by report name and date; failing lines are dropped. Any writer error → no AI questions (no template fallback is needed: the template questions are already there).
- Everyday phones need the `visit_brief` switch (notice on first use; parent agrees themselves on their profile). Flagships write them with Gemma on the phone (P1: switches gate cloud only).
- The PDF shows "Prepared for: <profile name>" so a parent's brief is clearly theirs; it is made on the phone and shared as a copy through the share sheet (`share_plus` 12.0.2; 13.x needs win32 6, see D-012). Printing is no longer used for the brief.

## D-025 Prototype's simulated cloud buttons removed
"Generate deeper brief with Cloud AI" and the chat's "Go deeper with Cloud AI" showed a disclosure, logged a row and then displayed canned text as if Gemini had answered; nothing was sent. With the real gateway in place they would mislead users and bypass the consent/send-log model, so they were removed: the brief button now runs the real doctor-questions flow, and Ask already answers through the writer selector.

## D-026 Demo data
- The prototype's seed gave **the user** the 95 → 104 → 110 series under real lab names. The spec puts that series on the parent and requires fictional data, so the seed was replaced by `DemoSeed` with invented labs (Northwind Diagnostics, Bluepeak Labs, Riverside Clinical Lab).
- "Explore with sample reports" (and the timeline/trends empty states) seed both profiles, creating the parent "Amma" if missing; a profile that already has documents is left alone.
- Report dates are relative to the day of seeding (30–300 days ago), so trends, relative dates and the 6-month brief always have data.
- Each report is a real one-page PDF (marked "FICTIONAL DEMO REPORT"), encrypted in the vault like an import, with its text indexed in `report_text`.

## D-027 Release APK is arm64-only, including plugin libraries
`ndk.abiFilters` in the release build type did not remove native libraries that some plugin AARs ship for other ABIs (`libdartjni`, `libdatastore_shared_counter`, `libmlkit_google_ocr_pipeline`). With `armeabi-v7a` folders present, a 32-bit-only phone could install the APK and crash at start (no 32-bit Flutter engine). `androidComponents.onVariants(withBuildType("release"))` now excludes `lib/armeabi-v7a/**`, `lib/armeabi/**`, `lib/x86/**` and `lib/x86_64/**` from release packaging. Verified: release APK has only `arm64-v8a` (70.2 MB, down from 88.8 MB); debug APK keeps all three ABIs.

## D-028 Default Gemini model → `gemini-3.8-flash` (24 Nov 2026)
First real call from a phone (debug build, App Check debug token) was rejected by Gemini: "models/gemini-2.5-flash is no longer available to new users… use models/gemini-3.8-flash". The compiled default (D-004) is now `gemini-3.8-flash`, matching the value published in Remote Config. Remote Config still overrides it. Debug builds now log the Remote Config fetch outcome (`[RemoteConfig] …`, switch values only) and why an answer fell back to the template (`[GroundedAnswerer] template: <reason>`), both inside `kDebugMode`.

## D-029 Pairing demo, phase 1: one owner per phone (24 Nov 2026)
Source: "Swaiva — Pairing and family alerts: demo plan" (replaces the two-profile scope; the build before it is tagged `showcase-2026-11-27`, work continues on `feat/pairing-alerts`).
- The profile switcher, "Add a parent" and the consent hand-over screen are removed. `activeProfileIdProvider` is now a plain `Provider<int>` that always returns `ProfileIds.self`; DAO methods keep their required `profileId` and the SQL filter, fixed to 1.
- Migration v4 deletes profile 2's rows (records, report text, chat, consents, send log), its profile row and the stored active-profile setting. Consent triggers are dropped and recreated inside the step. A migration only touches SQLite, so the vault paths of the deleted documents are queued in `app_settings.vault_orphans` and `VaultOrphans.sweep` deletes the files after start-up (paths that fail stay queued).
- Consents: `grant` no longer takes `agreedBySubject`; every switch belongs to the owner. Consents stay append-only.
- Demo data: one owner. The seed holds the 95 and 104 fasting glucose reports; the 110 report is `DemoSeed.alertReport`, saved live during the demo through the review screen (`stageAlertReport`), so saving it is what sends the family alert. After it is saved, the series is 95, 104, 110.
- Tests: the profile-isolation, profile-switcher and parent-consent tests are deleted; tests that used profile 2 only as a data container now use profile 1. New tests cover migration v4 and the live demo report.

## D-030 Pairing demo, phases 2–4: sign-in, QR pairing, family alerts (24 Nov 2026)
Source: "Swaiva — Pairing and family alerts demo plan". This deliberately reverses invariant 8 for this branch: Firebase Auth (anonymous), Cloud Firestore and Cloud Messaging are now used, for pairing and value-free alerts only. Records still never leave the phone.
- **Packages (exact pins):** firebase_auth 7.1.0, cloud_firestore 7.2.0, firebase_messaging 17.1.0, flutter_local_notifications 23.0.4, qr_flutter 4.1.0, mobile_scanner 7.5.0. No existing package changed version. Core library desugaring is on (flutter_local_notifications needs it).
- **Boundary:** only `lib/features/family/data/firestore_family_backend.dart` imports firebase_auth / cloud_firestore, and only `family_push.dart` imports firebase_messaging (architecture test). Everything else talks to the `FamilyBackend` interface, so pairing and alerts are tested with an in-memory fake.
- **Start-up:** anonymous sign-in, `devices/{uid}` token write (max 5, server timestamp, updated on refresh) and the `family_alerts` channel run after the first frame, never blocking launch. Notification permission is asked when pairing starts. `FirebaseMessaging.getToken()` is used although deprecated: `register()/onRegistered` yields an installation id, while the Cloud Function sends to registration tokens with `sendEachForMulticast`.
- **Remote Config:** `pairing_enabled` and `alerts_enabled`, default false. Off ⇒ Family shows "switched off"; alerts are neither written nor fetched.
- **Pairing:** 32-byte base64url code in `swaiva://pair?c=<code>`; Firestore sees only its SHA-256 (invite id = pair id). Invite lives 10 minutes (rules allow ≤ 15). The join is one transaction (read invite, check expiry and not own, create pair, delete invite); the rules refuse a pair whose invite still exists afterwards. Each phone stores the other's name locally (`family_pair`, migration v5); it is never sent. Unpair deletes `pairs/{id}`; the other phone watches that document and forgets the pair when it disappears. One pair per phone.
- **Alerts:** consent purpose `share_alerts` (off by default; notice says who receives, what they see, how to stop). It is not a Gemini purpose, so it lives in Family, not in Privacy Center's cloud switches (`ConsentPurpose.gemini`). After a reviewed save (`ReportReadFlow` and the demo report), `AlertBuilder` compares each value with the range printed on that report (rows without a printed range are skipped) and emits typed `AlertItem(test, direction)`, at most 10. Test names must pass a shape check (no 3+ digit runs) and `PayloadGuard`; `reportLabel` is the document type ("lab report"), never the title or lab. Consent and pair are re-checked right before the write. A `send_log` row records purpose `share_alerts`, provider `firebase`, model `firestore`, item count and characters — no content.
- **Flagship on-device extraction** saves rows before review, so it does not send alerts in this demo; the demo report uses the review screen on any phone.
- **Recipient:** on a foreground push, on opening a push, on start-up and on resume, alerts addressed to this account are copied to the local `family_inbox` and deleted from Firestore. A background push is shown by the system (the push has no health detail); fetching waits until the app is opened.
- **Backend:** `setup/setup.sh <project-id>` (checks tools, logins, billing; enables APIs; creates Firestore in asia-south1; TTL on `pair_invites.expiresAt` and `alerts.expireAt`; anonymous sign-in; deploys rules, the `(to, createdAt)` inbox index and two Node 22 functions: push on new alert, delete alerts when a pair is deleted). Remote Config switches and confirming TTL stay manual and are printed at the end.
- **Left out (per plan):** end-to-end encryption, check codes, rule/emulator tests, App Check for Firestore. UI never calls alerts "encrypted".

## D-031 Ask: writer choice, checked streaming, general answers (25 Nov 2026)
Asked for on the phone: a way to use Gemini for Ask, answers to general questions instead of "no results", and real streaming.
- **Writer choice (Privacy Center › Answers written by):** Automatic (default: Gemma on flagship phones with the model, otherwise Gemini), On this phone (Gemma), Google AI (Gemini). Stored in `app_settings.answer_writer`, read by `WriterSelector` at call time. Choosing Gemini goes through the `explain` notice; if that consent is later off (or the cloud is switched off / not configured), Gemma writes when the phone can run it, otherwise the template answer. `SWAIVA_AI_PATH` still wins over the choice.
- **Streaming:** writers stream (`AnswerWriter.writeStream`: LiteRT-LM `getResponseAsync`, Gemini `generateContentStream`). `GroundedAnswerer.answerStream` checks each finished sentence (`.`/`?`/`!` + space, or a line break) with the same number and citation checks, and shows it at once; sentences wait until the first cited one passes. A failing sentence cancels the writer (Gemma's `stopGeneration`) and the template answer replaces the reply, so unchecked text is never shown. Streamed Gemini calls keep the gateway order, write one `send_log` row when the stream ends, and stop at once if the consent is switched off mid-reply (invariant 2). Canned replies (greetings, help) are unchanged. The "Streaming…" badge now reads "Writing…".
- **General answers (changes invariant 6 for this one case):** a question that matches no record (no report-text hit; or a known test with no results) goes to `GeneralAnswerer` instead of the fixed "no results" text. The writer gets the de-identified question only (`WriterTask.general`, no facts; payload guard and send log as usual, purpose `explain`). The answer is labelled "General information, not from your reports." and may contain general numbers such as typical ranges, which are not checked against facts (the user chose "allow numbers, labelled"). Each sentence is refused if it cites fact ids, tells the person to take/stop/change a medicine or dose, diagnoses them, or claims to know their results; a refusal stops the writer and shows the old fixed text. If the writer is unavailable, the fixed text is shown, with a hint when Gemini consent is the reason. A report that mentions the words but has no results, and value questions that do have results, keep the grounded path.

## D-032 Dictionary test codes everywhere; Ask fixes from the phone test (25 Nov 2026)
Found on the phone: "What was my last fasting glucose?" said there were no results although the timeline showed three.
- **Cause:** the prototype's demo seed and keyword fallback used codes that are not in `assets/data/biomarker_dictionary.json` (`GLUCOSE_FASTING`, `GLUCOSE_PP`, `CHOLESTEROL_TOTAL`, `LDL_CHOLESTEROL`, `VITAMIN_D`, `VITAMIN_B12`). Ask resolves names through the dictionary (`GLU_FASTING`), and real imports store dictionary codes, so demo rows and imported rows were two different tests.
- **Fix:** the demo seed uses dictionary codes; migration v6 renames stored rows to the dictionary code; `LegacyCodes.equivalents` lets the test-history lookup accept either spelling (the prototype's keyword fallback and its tests still use the old names). A test checks that every mapped and demo code exists in the shipped dictionary.
- **Visit prep:** Ask opened the visit brief for any question containing "doctor", "visit", "brief" or "prepare". Now only requests to prepare (`VisitPrepIntent`: "prepare for my doctor visit", "visit brief", …) open it; "Why do doctors ask for fasting?" is answered in Ask.
- **General answer for a test with no results:** the writer is asked about the test itself ("What is the Vitamin B12 test, and what does it show?", written by code) instead of the user's "What was my last…?", which a general answer cannot address.
- **Ask header:** it showed the engine of the last reply, so one fallback made it say "Deterministic Engine" and offer to download Gemma although Gemma was installed. It now shows who is set to write the next answer (`WriterSelector.expectedEngine`: the choice, the verified model file, cloud availability) and updates when the choice changes. The header badge no longer overflows.

## D-033 Conversational citations; general questions skip the records (25 Nov 2026)
From the second phone test.
- **One mention per report:** citations used to append "(report, date)" after every sentence, so one answer could name the same report several times. `CitationSwapper.swap(shownLabels:)` now names a report at its first citation only and drops repeats; the streamed answer keeps the set across sentences. All cited facts still go to the sources list. This also fixed an old bug: the "space before a full stop" clean-up used `replaceAll(…, r'$1')`, which Dart does not expand, so a dropped citation left a literal `$1`.
- **General questions skip the records:** "Why do doctors ask for fasting before a sugar test?" named a test word ("sugar"), so the keyword matcher pulled the person's glucose results into the answer. `AskRouter.isGeneralQuestion` sends a question straight to `GeneralAnswerer` when it is phrased as a question ("why/what/how/is/does…", or "tell me about / explain…") and nothing points at the records: no first person or he/she/his/her, no "someone's", no past event (did/was/were/had), no record words (last, latest, report, result, history, trend, out of range, ultrasound, medicine…). "What are normal cholesterol levels?" is general; "What was my last fasting glucose?" and "Is Amma's sugar OK?" are not. If no general answer can be written, the dictionary description of a named test is shown, else a pointer to record questions.
- **Advice questions (same day):** "How can I reduce my cholesterol level" says "my", so it was treated as a records question and answered with a list of readings. `AskRouter.isAdviceQuestion` ("how can/should I…", "what can I do to…", "how to…", "ways/tips to…" + reduce/lower/raise/improve/control/manage/maintain/…) now counts as general even with "my" (record words still win). The answer opens with one code-written line, the latest stored value of the named test with its report and date ("Your latest Total Cholesterol was 189 mg/dL, printed range < 200 (Northwind…, 25 Oct 2026)."), then the labelled general answer. The value is never sent to the writer; the general sentence checks (no medicine or dose changes) still apply.

## D-034 Answers carry source links, not report names (25 Nov 2026)
Asked on the phone: the generated text should hold only a link; the report's name and date are already in the history card and the Sources list under the answer.
- `CitationSwapper.swap(marker:)` turns a cited fact into "[n]", where n is the number of that fact's entry in the answer's sources list (`GroundedQaService._sourceMarker`, matched by observation id). Computed facts ("calculated from your last 2 reports") keep their words. A link already shown in the answer is not repeated. The advice opener ("Your latest Total Cholesterol was 189 mg/dL… [1].") uses the same link.
- The chat renders "[n]" as a small numbered pill; tapping it opens that source, like tapping the Sources row.
- The spec's citation swap ("ids are swapped for report name and date") now ends in a link to that name and date; the template answer and visit-brief questions still write names. The DoD check asserts the link leads to the right report.
- Also: the chat formatter now highlights a whole range ("70-100 mg/dL") instead of only its second half.

## D-035 Report viewer: highlight the tapped row, name the tests (25 Nov 2026)
- The viewer draws PDFs and demo reports as a rebuilt page from the saved results. The blue box used stored page positions (made for photos of reports), which do not line up with that layout, so it sat below the table. The box is now drawn only over photos (`image/*`); on the rebuilt page the selected row highlights itself, as it already did on tap.
- Opening the viewer from a source (Ask's source links and Sources rows, Trends points, Timeline results) passes the result's id (`observationId`), so that row and its chip are selected on arrival.
- The chips under the page showed internal codes (`CHOL_TOTAL 189 · p1`); they now show the printed test name and unit (`Total Cholesterol 189 mg/dL · p1`). The prototype's widget test that checked the old chip text was updated to the new label.
- The Timeline out-of-range flags, Home trend cards, the Trends chart title and the visit-prep list also showed codes (`CHOL_LDL 118`); they now show the printed test name. The review screen keeps the code as its header, since that screen is for checking extractions.

## D-036 Switch the writer from Ask (25 Nov 2026)
The engine badge in Ask opened the prototype's information sheet (Gemma download, plus "Native OS AI" and "rule-based engine" cards that could not be chosen, under "Runs 100% on your device"). It is now "AI for Ask": the same Automatic / On this phone (Gemma) / Google AI (Gemini) choice as Privacy Center (`AnswerWriterSection`, with the consent notice for Gemini), a one-line note on what leaves the phone for the current choice, then the Gemma model card (download, import, delete). The two cards that could not be chosen are gone. The header badge updates when the choice changes.

## D-037 No app lock on a phone without a screen lock (25 Nov 2026)
Found on the second test phone (Nothing Phone (1), fingerprint hardware, no screen lock and no fingerprint enrolled): Swaiva showed its lock screen, the prompt failed at once ("Authentication failed"), and there was no way in. local_auth's `isDeviceSupported` is true whenever biometric hardware exists, so it cannot tell this case apart.
- `MainActivity` exposes `swaiva/device_security › isDeviceSecure` (`KeyguardManager.isDeviceSecure`). `BiometricService.isDeviceSecure` asks it on Android only (true elsewhere or if the check fails, keeping the old behaviour); tests inject the answer.
- No screen lock ⇒ `AppLockState.noScreenLock`: the vault opens without a prompt, "Lock vault now" and the 60-second re-lock do nothing, and Privacy Center's App Lock row says "This phone has no screen lock, so Swaiva cannot lock. Set a PIN or fingerprint in Android Settings › Security to use it." The user's lock setting is kept, and a screen lock set up later is noticed on the next resume. The prompt errors `NotAvailable`, `PasscodeNotSet` and `NotEnrolled` are treated the same way.
- Records stay encrypted at rest either way (database key and vault key in the Android Keystore); the app lock only hides the screen, and without a phone lock it could not do that safely.

## D-038 Light theme and the new design layout (25 Nov 2026)
The new design (`swaiva-mobile-2.html`) comes with its own palette (a light "Sage" mode with lime and black). We follow its layout, components and spacing but keep the app's colours:
- **Dark** keeps Cosmic Slate exactly as it was (it is the design's dark mode too).
- **Light** is the same slate-blue family on a cool light ground: ink `#0B0E12` takes the design's black, pastel blue `#B4D7FF` takes its lime "on" accent, and surfaces are `#FBFCFD` / `#EEF2F6` / `#EBF0F4` on `#E3E9EF`. Its layout follows the design's light mode: borderless filled cards, rounder radii, white round icon chips, an ink pill nav with the add button to its left.
- **Tokens:** colours live in one `ThemeExtension` (`SwaivaColors`, read with `context.sw`) with dark and light values. `AppColors` (dark-only constants) was removed so no screen can keep a dark-only colour. Fixed exceptions, which look the same in both themes: rendered document pages, the PDF preview and the QR code (white paper).
- **Contrast:** `test/unit/theme/contrast_test.dart` checks every text/background pair for WCAG AA in both themes: 4.5:1 for text, 3:1 for icons and large text, with translucent fills blended over what they sit on. Four colours were darkened to pass:
  - dark paper body: `#526A7E` → `#4D6579`
  - paper badges: high, ok and review
- **Appearance:** Privacy Center › Appearance offers System / Light / Dark, stored in `app_settings.appearance`. The default follows the phone.
- **Home:**
  - Two tiles follow the design: "Add a report" opens the add sheet, which holds the scan and upload choices that used to be inline buttons; "Visit brief" opens the brief in Ask.
  - Hero chips say "Records stay here" and "Gemini · only with consent".
  - Timeline rows show a flag badge (`3 HIGH`, `PRESCRIPTION`, `IN RANGE`).
- **Header and nav:** the bell opens Family alerts (it only showed a static message before); the greeting follows the time of day; the nav tab reads "Ask".
- **Not taken from the design:** the profile switcher and "Add a parent" (one owner per phone, D-029).

## D-039 Fixes from a code review (25 Nov 2026)
- **Master key:** `KeystoreProvider` makes a new key only when storage says there is none. A failed read, a bad base64 value or a key of the wrong length throws `MasterKeyUnavailable` and leaves the stored key alone (a new key would make every saved file unreadable). A failed write also throws now. Concurrent first calls share one load. Only test runs with no plugin or no binding fall back to an in-memory key.
- **PII scrubber:** a 6-digit number is treated as a PIN code only after a PIN/postal word or an Indian city name (list in `pii_scrubber.dart`), so lab values like a platelet count of 250000 survive. Aadhaar runs before phones, and the phone pattern may not start inside a longer digit run; a leading `0` counts as part of the phone.
- **Units:** `mmol/L` stays `mmol/L` (it equals `mEq/L` only for monovalent ions); the micro sign `µIU/mL` maps to `μIU/mL`.
- **Review screen:** edits go through `ObservationEdit`: the value is the single number in the text (minus signs kept; two numbers or none → no number), an edited range is re-parsed with `DraftResult.parseRange`, and the flag is recomputed with `DraftSaver.flagFor`. With nothing changed, the report's own flag stays.
- **Ask tool matching:** `QaToolDispatcher` matches whole words. Bare "range" no longer means out of range ("out of range", "not in range", "outside" do).
- **Trend chart:** the All/1Y/6M/3M tabs filter the chart and the readings list, counted back from the latest reading (not today) so old reports still show. The card header and sparkline always show every reading.

## D-040 One nav layout; text no smaller than 11 (25 Nov 2026)
- **Nav:** both themes use the pill nav with the add button to its left on every tab but Ask, a filled pill behind the active item, 11px labels. Only colours differ (dark: translucent slate bar with backdrop blur and a blue add button; light: ink bar and ink add button). Replaces the dark layout in D-038 (full-width bar, tinted square on the active icon, add button floating above the nav on Home and Timeline only). `test/widget/navbar_themes_test.dart` checks the layout matches in both themes.
- **Text size:** on-screen text is at least 11 (Material's smallest text style). Eyebrows, badges, chips, chart axes and small labels went from 7–10.5 to 11; chart axis space grew to fit. Exceptions: the printed PDF brief, the mock report page in the source viewer, and the logo tagline. An architecture test enforces it.
- **Contrast:** every light-theme text token passes 4.5:1 on every surface it can sit on. The one failure in use was the import sheet's upcoming steps, drawn at 40% opacity; they now use the muted text colour at full opacity.

## D-041 More fixes from a code review (25 Nov 2026)
- **Number check and list numbering:** a list marker (one or two digits, then `.` or `)`, then whitespace or the end, at the start of a line or of a streamed sentence) is not counted as a number. Writers sometimes answer as a numbered list, and "1." alone failed the check, so a correct answer fell back to the template. Three-digit numbers and decimals are never markers, and every other number on the line is still checked, so invariant 6 holds for values.
- **Ask: a named test first.** `QaToolDispatcher` resolves a named test before the out-of-range rule, so "Is my glucose test high?" gets the glucose history (each reading carries its flag) instead of every flagged result. The out-of-range list answers only questions that name no test.
- **Draft save in one transaction.** `AppDatabase.transaction` runs a body under a `SAVEPOINT`, so it nests; `insertObservations` uses it and `DraftSaver.save` wraps the observations, report text and document status in one. A failure saves nothing, so a retry cannot duplicate rows.
- **Vault wipe.** Also deletes `family_pair` and the personal settings (`user_profile_name`, `_age`, `_sex`, `vault_orphans`); the onboarding flag and appearance stay. The master key is cleared after the files. The wipe button unpairs in Firebase first (best effort: offline, the local pair is still forgotten and the remote pair is left to the other phone).
- **Trends in one unit.** A trend uses the readings in the unit of the latest reading that has one (case, spaces and µ/μ ignored); readings with no unit stay. Readings in another unit are left out rather than converted: conversion factors differ per test, and the trend maths stays a plain comparison of printed values.
- **One import at a time.** `DocumentIngestionService.scanDocument` and `pickFiles` share one in-flight guard. The progress screen stays on the tab's navigator (the review screens it opens are pushed there too), so it is not moved to the root navigator.

## D-042 Everyday phones pre-fill the review screen from rows read on the phone (25 Nov 2026)
Issue `_coder/issues/001_issue_read-reports-without-typing.md`. D-020 left everyday phones with an empty manual form whenever `read_report` was off, declined or unavailable, so a real report meant typing every value.
- **Where rows come from:** `MlKitOcrReader` already ran the prototype extractor's layout pass per page for the report date; it now keeps its rows (`OcrText.localRows`). If that finds none, `OnDeviceDrafts.fromText` runs the extractor line by line on the OCR text (`LocalDocumentExtractor.extractFromText`, split out of `extractAndSaveFromText` with no database writes; the save path is unchanged).
- **When they are used:** the manual path (consent off, declined, cloud off or not configured) and the cloud path when Gemini returns no rows or fails. Gemini rows still win when there are any. Nothing is sent and nothing is saved before Save; the banner says the rows were read on this phone.
- **Only what is printed:** a draft keeps a value only if it is printed in the OCR text (`DraftResult.isPrintedIn`, now shared with `CloudExtractor`), the range text only if printed (never the dictionary default the extractor fills in for its own flow), and a unit only if printed as written or in a spelling `standardizeUnit` maps to it. Missing units and ranges stay empty for the person to fill in. Abnormal flags are still computed in `DraftSaver` from the printed range.
- **Flagships** keep the prototype's extract-and-save flow (spec: on-device extraction stays as it is).

## D-043 Test dictionary 1.1.0: missing common tests and misfiled rows (25 Nov 2026)
Issue `_coder/issues/001_issue_read-reports-without-typing.md`, plan step 6. `assets/data/biomarker_dictionary.json` goes from 67 to 102 tests.
- **Added:** absolute neutrophil, lymphocyte, eosinophil, monocyte and basophil counts; RDW-SD, MPV, PDW; estimated average glucose; BUN/creatinine and urea/creatinine ratios; urine albumin/creatinine ratio and urine microalbumin; ionized calcium, magnesium, bicarbonate; LDH, amylase, lipase, CPK; Lp(a), apolipoprotein A1 and B and their ratio; folate; prolactin, FSH, LH, estradiol, total and free testosterone, cortisol, PTH; transferrin, UIBC.
- **Rows that were filed under another test** (longest alias wins, so the new names take them): RDW-SD was RDW-CV; BUN/creatinine and urea/creatinine ratios and the urine albumin/creatinine ratio were creatinine; ionized calcium was calcium; urine microalbumin was albumin. Those results were joining the wrong trend. Stored rows are not moved: the demo data has none of these names and real reports are not in use yet (`kFictionalDataOnly`). If real data predates this, a migration can re-file rows by `raw_test_name`.
- **No default range where it depends on method, sex, age or units** (hormones, enzymes, Lp(a), apolipoproteins, folate, eAG, absolute counts, PDW, urine microalbumin, urea/creatinine ratio). The flagship extractor uses the default range to set the abnormal flag when a report prints none; an empty one leaves the flag unknown instead of guessing. Drafts never use defaults (D-042).
- **Aliases left out on purpose:** two-letter forms (`lh`, `e2`) only match a cell that holds nothing else; three-letter forms that could be a lab's or hospital's name (`abc`, `amc`, `alc`); `lp(a)`, whose cleaned form "lp a" would match inside "help a" through the 4-character substring fallback. Kept with a known limit: "lipoprotein (a)" cleans to "lipoprotein a", so a question containing "lipoprotein and…" resolves to Lp(a) and gets a labelled general answer about it (tested).
- `TRANSFERRIN_SAT` gains "transferrin sat" and "% transferrin sat" so the new Transferrin entry does not take those rows.
- Version string `1.0.0` → `1.1.0`; nothing reads it.

## D-044 Draft-quality benchmark; a pre-filled name always leads back to its test (25 Nov 2026)
Issue `_coder/issues/001_issue_read-reports-without-typing.md`, plan step 7.
- **Benchmark:** `test/benchmark/draft_quality_benchmark_test.dart` scores `OnDeviceDrafts.fromText` against hand-checked rows in `test/benchmark/fixtures/draft_reports/` (rows found, values, units, ranges, extra rows, report date). Codes are given by `DraftSaver.codeFor`, so it scores what would be saved. Six synthetic fixtures, one OCR quirk each, are gated on floors that only go up. Real de-identified fixtures go in `real/`, which is git-ignored, and are reported without floors. Any pre-filled value not printed in the text fails either set. ML Kit's layout pass needs page images and is not covered.
- **Fix found by it:** the extractor strips `:=-*` from a printed name, so "Non-HDL Cholesterol" became "NonHDL Cholesterol", and `DraftSaver` re-matched that to total cholesterol; "RDW-CV"/"RDW-SD" became fallback codes. A reviewed row would have been saved under the wrong test. `OnDeviceDrafts` now checks that a row's name leads back to the extractor's code and otherwise shows the dictionary's name for the test. The extractor's own names are unchanged (flagship path).
- **Found, not fixed here** (extractor, also on the flagship path): thousands commas ("7,800" read as 7); `g/dL` matched inside `µg/dL`, which also passes the printed-unit check; a test name with a digit ("Free T4") stops the value on the next line from being joined; tables read column by column are not paired on the text path. Numbers in `_coder/reports/001_report_draft-quality-baseline.md`.

## D-045 Extractor fixes from the draft benchmark (25 Nov 2026)
Issue `_coder/issues/006_issue_extractor-bugs-found-by-the-draft-benchmark.md`. All in `lib/core/ai/local_document_extractor.dart`, so they also apply to the flagship path; bug fixes only, no new behaviour beyond reading what is printed correctly.
- **Units are whole tokens.** One unit pattern (`_unitRegex`) replaces the old list: a unit is not matched inside a longer one (`g/dL` in `µg/dL`, `fl` in `Flag`), and it now covers µg/dL, mcg/dL, ng/dL, mIU/mL, µmol/L, nmol/L, mg/L, mg/g, lakh and million counts, /hpf and mm/hr. `standardizeUnit` maps micro sign, `u` and `mcg` spellings to Greek mu, plus `ng/dL`, `mIU/mL`, `mg/L`, `fL`, `million/μL`. `OnDeviceDrafts` checks a printed unit on token boundaries too (spaces around `/` ignored, line breaks kept).
- **Grouped numbers.** Values and ranges accept `7,800` and `2,50,000` (`_num`); generic rows too. `valueText` keeps the printed form, `valueNumeric` drops the commas.
- **A digit in the name is not a value.** "Has a value" means a digit after the matched name (`_hasValueAfterName`) in the row, line and text-line paths, so "Free T4" / "HbA1c" / "Vitamin B12" with the value on the next line are read.
- **Names keep inner hyphens.** Separators are trimmed from the ends of a name only ("Non-HDL Cholesterol", "RDW-SD"); the D-044 guard stays.
- **Tables read column by column (text path only).** `_pairColumns` pairs a run of 2+ test names with exactly as many value-only lines within two lines below, then optional unit and range blocks of the same count; anything less regular is left alone. In the text loop, a name directly under another bare name no longer takes the next line as its value (it was taking the first value of the column, e.g. sodium's 139 as potassium).
- **Benchmark:** synthetic set 52/52 rows and values, units 50/51, ranges 51/51, no extra rows. Fixtures 01–06 were written around these bugs; fixture 07 (pipe table with a Method column) was added after the fixes as a check they were not tuned to, and scored 10/10 with one unit miss: the A/G ratio gets the dictionary unit "ratio", which passes the printed check because "ratio" is in the test's name. Left as is (no scale error). Real report layouts are still unmeasured.

## D-046 Extractor and dictionary fixes from the image field test (26 Nov 2026)
Issue `_coder/issues/007_issue_extractor-cases-from-the-image-field-test.md`, plan `_coder/plans/002_plan_fix-extractor-field-test-cases.md`. Bug fixes in `lib/core/ai/local_document_extractor.dart` and the dictionary, as in D-045: they make the extractor read what is printed, under the right test, so they reach the flagship path too. Measured on 11 de-identified sample-report OCR texts (git-ignored `real/` fixtures, 134 rows) and synthetic fixtures 08–11.
- **Patient and report details are not results.** A line or layout row with a patient or report label (name, age, sex/gender, "33 Years/Male", referred by, registered/collected/received/reported on or date, phone/mobile, UHID, patient ID/code, PID, sample ID, barcode, lab/bill/invoice/report number) is skipped, and never joined as another row's value (`LocalDocumentExtractor.isPatientDetail`). An age had become Transferrin Saturation 33 %. A result row with "Male" or a date in its method text still reads.
- **Symbol aliases.** An alias that loses a symbol when cleaned and ends up under four characters (`sat %` → `sat`) matches only a cell that holds nothing else, unless another alias, name or code spells the same key plainly.
- **The 4+ character substring fallback starts at a word.** "globulin" no longer matches inside "immunoglobulin"; a value glued to a name ("hemoglobin13.5") still matches. New test `IGE_TOTAL` (no default range: the cut-off depends on the lab and age); `kUA/L` and `kU/L` are read as units.
- **A section header never takes another test's value.** After a test name with no value, the next line or layout row is joined only when it is not another test's row with its own value; when it is the same test's row ("HEMOGLOBIN" over "Hemoglobin (Hb) 12.5"), that row is read alone so its printed name wins, and the layout path does not read it again as a generic row. One rule (`_nextRole`) for the text loop, the layout rows and the layout lines fallback.
- **PDW-CV and PDW-SD** get their own codes (`PDW_CV` %, `PDW_SD` fL, no default ranges), as RDW did in D-043; plain "PDW" stays `PDW`. A report printing both lost the second row.
- **"Ionic calcium"** is ionized calcium, not total calcium.
- **A minus sign before the value is kept** when it follows the start, a space or ':' (not a digit or letter, so ranges and "TSH-3.2" are unchanged): "Monocytes % -23.5" is -23.5, not 23.5. Column tables accept a negative value line.
- **An ambiguous value is marked, not guessed.** When two or more bare numbers (not glued to letters or symbols, so "1st" and "10^6" do not count) sit between the name and the unit or range, the first is still taken (layouts with "result, previous result" need it), and the row's confidence drops to 0.5 (`LocalDocumentExtractor.ambiguousValueConfidence`). Drafts show a "check this value" hint for it (D-047). On the flagship path such a row now leaves the document as "needs review" (confidence under 0.85), which is what the status is for.
