# Swaiva — Prototype Performance & Benchmarking Report

**Scope:** static audit of `swaiva-app` (working tree on `main`, 2026-11-21) plus host-side micro-benchmarks on synthetic data.
**Audited by:** QA / performance review (automated, Claude Code).
**Ground rules followed:** no product code modified, synthetic data only, no network calls during tests, measured values kept apart from estimates.

> **Platform note.** Swaiva is a **Flutter (Dart) app**, not a native Kotlin app. There is **no Room and no SQLCipher**. Storage is plain SQLite through `package:sqlite3` (`lib/core/database/app_database.dart`). The only Kotlin is the stock `MainActivity`. Android config: `minSdk 29`, `targetSdk 35`, `compileSdk 37` (`android/app/build.gradle.kts`).

---

## Measurement environment (for every "Actual" value)

| Item | Value |
|---|---|
| Host | Apple M1, 8 GB RAM, macOS (Darwin 25.6) |
| Runtime | `flutter test` → Dart VM, **JIT, debug asserts on** (Flutter 3.47.2) |
| Harness | [`benchmarks/perf_microbench_test.dart`](perf_microbench_test.dart). Raw output: [`raw_host_results.json`](raw_host_results.json) |
| Data | Synthetic 10-biomarker lab page, generated observations, random bytes |
| Android device / emulator | **None used.** No device or emulator was attached, so nothing below was measured on Android. |

Host timings show **relative cost and algorithmic scaling only**. Android numbers have to come from a real device running a profile/release (AOT) build.

Existing test suite: **128 / 128 tests passed in 14 s** (`flutter test --timeout 60s`). In an earlier run, `test/widget/biometric_app_lock_test.dart` hung for several minutes while a second `flutter test` process was running at the same time. It did not hang when re-run alone, so treat it as **possibly flaky**.

---

## A. Implementation overview

| Feature | Status | Can measure? | Evidence |
|---|---|---|---|
| PDF / image import | **Built** | Device only (uses the `file_picker` plugin) | `lib/features/vault/presentation/document_ingestion_service.dart` (`pickFiles`, `scanDocument` via ML Kit Document Scanner) |
| Document ingestion (encrypt → OCR → parse → DB) | **Built** | Device only end to end. Encrypt and parse steps measured on host | `DocumentIngestionService` → `DocumentVaultRepository.ingestBytes` → `LocalDocumentExtractor.extractAndSaveDocument` |
| Encrypted document storage | **Built** | ✅ Host | `lib/core/security/encrypted_vault.dart`: AES-256-GCM from the pure-Dart `cryptography` package. Key is in `flutter_secure_storage` (`keystore_provider.dart`) |
| PDF rendering | **Built** (first 3 pages only, 150 DPI) | Device only (`Printing.raster` is native) | `local_document_extractor.dart:109` |
| ML Kit OCR | **Built** (Latin script) | Device only | `local_document_extractor.dart:178`: `TextRecognizer` → spatial row clustering |
| On-device AI extraction (Gemini Nano / Gemma) | **Not built** | ❌ | Extraction is fully **rule-based** (regex + dictionary). `StructuredExtractionService` (`lib/core/ai/structured_extraction_service.dart`) takes LLM JSON, but nothing in `lib/` calls it. No model prompt is used for extraction. |
| Biomarker normalisation & validation | **Built** | ✅ Host | `lib/core/normalizer/biomarker_dictionary.dart`, `ocr_token_verifier.dart`, `assets/data/biomarker_dictionary.json` |
| Database (Room / SQLCipher) | **Room/SQLCipher: Not built.** Plain SQLite + FTS5: **Built** | ✅ Host | `app_database.dart`: `sqlite3.open(dbPath)`, no key and no cipher pragma |
| Timeline & report sorting | **Built** | ✅ Host (query). UI on device | `getAllDocuments`: `ORDER BY COALESCE(report_date, imported_at) DESC` |
| Biomarker trend calculations | **Built** | ✅ Host | `lib/features/trends/domain/trend_calculator.dart` |
| Source references & OCR bounding boxes | **Partly built** | Device only (needs real ML Kit boxes) | Normalised bboxes come from ML Kit lines (`local_document_extractor.dart:602`). **Every observation is stored with `pageNum: 1`**, including those from PDF pages 2–3 (lines 220, 601, 672…). Some paths store hard-coded boxes (`:870`, `:1165`). |
| Local conversational AI | **Partly built** | Deterministic path: ✅ Host. LLM path: ❌ | `lib/core/ai/local_llm_service.dart`. See section C: the Gemini Nano path is wired but never initialised, and the "Gemma 4" path is a text template. |
| AI response safety filtering | **Built** (regex) | ✅ Host | `lib/core/ai/safety_guardrail.dart`, applied in `grounded_qa_service.dart:88` |
| Visit brief PDF generation | **Built** | ✅ Host | `lib/features/appointment_prep/domain/visit_brief_service.dart` (`pdf` package, built-in Helvetica) |
| PII scrubbing & cloud consent | **Built** (scrubber, disclosure modal, consent log) | ✅ Host (scrubber) | `lib/core/security/pii_scrubber.dart`, `disclosure_modal.dart`, `ask_prep_screen.dart:1531-1615` |
| Cloud relay integration | **Partly built**: client exists, never called | ❌ | `lib/core/ai/cloud_relay_client.dart` has no call sites. On "Approve", `ask_prep_screen.dart` shows a **hard-coded** "Cloud AI" brief. `cloudRelayBaseUrl` = `https://relay.swaiva.internal` (placeholder). |
| Billing / subscriptions | **Not built** (deliberate) | N/A | No billing dependency in `pubspec.yaml`. `test/unit/compliance/monetization_ban_test.dart` guards against adding one. |

---

## B. Performance benchmarking

"Actual" = median / p90 on the M1 host VM (see environment table). "Predicted" = estimated for a **mid-range Android device** (e.g. Snapdragon 7-series or Tensor G-class, 6–8 GB RAM, release AOT build) unless stated otherwise.

| Feature | Metric | Actual result (host) | Predicted range (Android) | Confidence | Notes |
|---|---|---|---|---|---|
| Encryption | Encrypt + write, 100 KB | 7.1 / 9.9 ms (n=15) | 5–30 ms | Medium | `cryptography` without `cryptography_flutter` runs **pure-Dart AES-GCM** on the CPU, not the platform crypto provider |
| Encryption | Encrypt + write, 1 MB | 65 / 68 ms (n=15) | 50–250 ms | Medium | Cost grows linearly, about 63 ms/MB on host |
| Encryption | Encrypt + write, 5 MB | 322 / 373 ms (n=5) | 0.25–1.3 s | Medium | Whole file is held in memory (plaintext + ciphertext, about 2× file size) |
| Decryption | Read + decrypt, 1 MB / 5 MB | 64 / 66 ms; 316 / 317 ms | 50–250 ms; 0.25–1.3 s | Medium | Paid every time the provenance viewer opens a document |
| PDF import | Import processing time (pick → encrypted) | Not measured | 0.1–1.5 s for a 1–5 MB PDF | Medium | Dominated by encryption (above) plus file I/O |
| PDF rendering | Raster time per page at 150 DPI, plus PNG encode and temp write | Not measured | 0.2–0.8 s/page | Low | `Printing.raster` (PDFium), then `toPng()`, then a disk write. A page is about 1240×1754 px. |
| OCR | Seconds per page (ML Kit Latin) | Not measured | 0.3–1.5 s/page | Medium | Bundled ML Kit text-recognition model. The `TextRecognizer` is created and closed **for each page** (`:178`, `:186`), which adds init cost every time. |
| Rule-based extraction | Parse + normalise + persist, 1 page (text path) | 2.5 / 2.7 ms (n=30) | 3–20 ms | High | Synthetic 10-biomarker page; all 10 extracted. Small next to OCR. |
| Document ingestion | End-to-end time, 3-page PDF | Not measured | 2–6 s | Low | Sum of encrypt, raster, OCR and parse. Pages run **one after another**. PDFs longer than 3 pages are silently cut at page 3. |
| AI extraction | Inference latency | Not measurable | Cannot estimate from codebase | — | No LLM extraction path exists |
| Database | Insert 100 observations (one transaction, includes schema init) | 1.1 / 2.5 ms (n=30) | 2–15 ms | High | Prepared statement inside a transaction (`app_database.dart:345`) |
| Database | Query a biomarker series (200 points) | 0.54 / 0.60 ms | 1–5 ms | High | Uses `idx_obs_canonical_date` |
| Database | FTS5 search over 200 OCR'd docs | 0.33 / 0.39 ms | 1–5 ms | High | |
| Timeline | Load and sort 200 documents | 0.61 / 1.0 ms | 1–8 ms | High | Query only. First frame of the UI was not measured. |
| Trend calculation | `computeTrends`: 100 / 1k / 10k observations | 0.03 / 0.17 / 1.0 ms | <1 / <2 / 2–10 ms | High | O(n log n) grouping and sorting. Recomputed on every build of the Home and Trends screens. |
| PII scrubbing | One report (~420 chars) / 20 reports (~8.4k chars) | 0.10 ms / 1.8 ms | <1 ms / 2–10 ms | High | 6 regex passes, linear in text length |
| Safety filter | Evaluate one user query | 0.011 ms (n=200) | <0.1 ms | High | |
| Local Q&A, deterministic engine | Question to full answer | 0.97 / 1.15 ms (n=30) | 2–10 ms (+ ~15 ms per 3-word chunk if `simulateStreamDelay` is on) | High | Retrieval, trend calculation, templated text |
| Local Q&A, Gemini Nano | Question to answer | Not measured | 2–8 s for ~80 output tokens; first token 0.5–2 s | Low | Prompt is ~250–400 tokens. A new model and session are opened and closed for **every** question (`local_llm_service.dart:157-170`). Only applies on AICore devices. |
| PDF export | Build visit brief + render PDF | 0.70 ms + 2.7 ms (5 KB PDF) | 10–80 ms total | High | Built-in Helvetica, no font loading. `Printing.layoutPdf` (system print dialog) not included. |

---

## C. AI model assessment

| Question | Finding | Evidence |
|---|---|---|
| Is Gemini Nano actually integrated? | **Partly.** The code path exists: `flutter_edge_ai` 2.7.1 → `flutter_edge_ai_builtin_ai` 0.4.3 → `flutter_local_ai` 0.4.0 → **ML Kit GenAI Prompt API** (`com.google.mlkit:genai-prompt:1.0.0-beta4`, Android AICore). **But** `LocalLlmService.initializeRegistry()` and `ensureReady()` are **never called** anywhere in `lib/`. That means `FlutterEdgeAi.openModel` is likely to fail, and the code then falls back silently to a template labelled "Local AI Fallback". | `local_llm_service.dart:31-41, 101-104, 150-178`; grep finds no call sites |
| Availability probe | The timeout is forced to **50 ms** in production code. The package docs say this setter is "overridable only for tests". On a real device a slower AICore probe will report `unavailableOther`, and the app will drop to the deterministic engine. | `local_llm_service.dart:47`; `flutter_edge_ai_builtin_ai-0.4.3/lib/src/availability.dart:20-33` |
| Is Gemma available as a fallback? | **No.** `AiInferenceEngine.gemma4LiteRt` only returns `_streamConversationalExplanation`, a **string template** that joins facts together. No LiteRT or LLM inference code exists anywhere. | `local_llm_service.dart:126-135, 237-282` |
| Are model downloads implemented? | **Partly.** In **debug builds** (`kDebugMode`) the "download" is a timer that writes a 31-byte mock file (`LITERT_GEMMA_4_E2B_MOCK_PAYLOAD`). Once that file exists, the app labels answers as "Gemma 4". In release builds it streams from a placeholder bucket URL with **no checksum or signature check**, and no code consumes the file afterwards. | `local_ai_model_manager.dart:131-139, 140-188, 190-225` |
| Is inference genuinely on-device? | Every **answer text** currently produced is generated on-device by deterministic Dart code, with no network involved. Whether genuine **LLM** inference ever runs is unverified and unlikely in the current wiring (see the two rows above). | — |
| Inference API | ML Kit GenAI Prompt API (AICore) through `FlutterEdgeAi.openModel(BuiltInAiModels.forCurrentPlatform)`. Temperature 0.2, streamed tokens. | `local_llm_service.dart:150-171` |
| Hardware / Android compatibility | Gemini Nano: AICore-capable devices only (recent flagships, e.g. Pixel 9-class and recent Samsung flagships; check Google's current list). The plugin needs minSdk 26 and the app sets 29. ML Kit OCR and the document scanner: any Play-services device on API 29+. | `flutter_local_ai-0.4.0/android/build.gradle:43-49` |
| Memory / storage | Gemini Nano: AICore manages the model weights at system level, so they do not count against app storage. Expect roughly 1–2 GB of transient RAM while it runs (low confidence). Gemma 4 E2B as declared: **2.58 GB** on disk (`gemma4SizeBytes`). If ever implemented, expect about 3–4 GB peak RAM (low confidence). App-side: the vault holds whole files in memory twice, so a 5 MB PDF uses about 10 MB, and ML Kit OCR peaks at roughly 50–150 MB per page. | `local_ai_model_manager.dart:24` |
| Expected inference latency | See section B: about 2–8 s per answer with Gemini Nano, plus model and session setup on every call. **Low confidence.** Needs device validation. | — |

**Golden benchmark caveat.** `test/benchmark/extraction_golden_benchmark_test.dart` prints accuracy for "Arm A (Pure 2B Vision Model)". Arm A is **simulated** with hard-coded field counts (lines ~97-104). Arm B checks golden values against golden OCR text, so it never runs OCR. Neither arm is a real model or OCR accuracy measurement, and they **should not be presented as results**.

---

## Security & privacy review (static)

| # | Severity | Finding | Evidence |
|---|---|---|---|
| S1 | **High** | **Health data is stored in plaintext SQLite.** Extracted values, full OCR text (FTS5), chat history and consent payloads are in `swaiva_vault.db` with no SQLCipher or column encryption. The "AES-256-GCM vault" covers source files only. | `app_database.dart:24-40` |
| S2 | **High** (verify) | **Android Auto Backup is not disabled.** The manifest sets neither `android:allowBackup` nor `dataExtractionRules`, so the default is on. That plaintext DB can be uploaded to the user's Google Drive backup, which is unintended network egress of health data. | `android/app/src/main/AndroidManifest.xml` |
| S3 | Medium | **Plaintext copies are left in cache.** Images returned by ML Kit Document Scanner and files copied in by `file_picker` are read but never deleted. Rasterised PDF pages are written as plaintext PNGs to the temp directory (and deleted afterwards). | `document_ingestion_service.dart:46-50, 122-125`; `local_document_extractor.dart:111-128` |
| S4 | Medium | **The "Cloud AI" result is fabricated in the UI.** Approving the disclosure records consent and then shows a hard-coded brief as "Deeper visit brief generated with Cloud AI". No data is sent, which is good for privacy, but it misrepresents the output in a demo. | `ask_prep_screen.dart:1572-1582` |
| S5 | Medium | **Model download has no integrity check** (no hash or signature) and uses a placeholder URL. | `local_ai_model_manager.dart:144-188` |
| S6 | Low | **The master key can be silently regenerated.** If the secure-storage read throws, a new key is generated and written, which makes existing vault files undecryptable. | `keystore_provider.dart:25-61` |
| S7 | Low | `removedIdentifiers` on the visit-brief payload is a **hard-coded list** of what was removed, not one derived from the scrubber. The PII regexes are India-specific (Aadhaar, +91, PIN). | `ask_prep_screen.dart:1553-1558`; `pii_scrubber.dart:31-61` |
| ✅ | — | Consent is enforced: the relay can only be reached through `DisclosureModal`, and every decision is logged. The 32 KB outbound cap is enforced in the client. Logs (`debugPrint`) contain only counts and paths, no PHI. The only network code that can actually run is the release-mode model download. | `cloud_relay_client.dart:56-61`; `local_document_extractor.dart:182-190` |

---

## D. Not measurable yet, and the smallest change to fix that

| Feature | Why not | Smallest change to make it measurable |
|---|---|---|
| OCR seconds per page, PDF raster time, end-to-end ingestion | Native plugins; no Android device or emulator was used | Add an `integration_test/` with `Stopwatch` around `extractAndSaveFromPdf` / `extractAndSaveFromImage` using 3–5 synthetic PDFs. Run `flutter test integration_test --profile` on one mid-range and one flagship device. |
| Gemini Nano Q&A latency | Registry is never initialised, model is never provisioned, probe timeout is 50 ms | Call `LocalLlmService.initializeRegistry()` in `main.dart`, remove the 50 ms override, call `ensureReady()` behind an opt-in. Then time first token and total on an AICore device. |
| Gemma 4 fallback latency | No inference implementation exists | Implement LiteRT-LM inference first. Until then there is nothing to benchmark. |
| On-device AI extraction | Not built | Connect `StructuredExtractionService` to an LLM prompt. Only after that can the golden benchmark compare real arms. |
| Cloud relay round-trip | Client is never called; URL is a placeholder | Out of scope for an offline prototype. Mock server only. |
| Extraction accuracy | Golden benchmark is simulated or circular | Feed rendered synthetic PDFs through real ML Kit OCR on a device and score against ground truth. |
| UI frame timing (timeline, charts) | Needs a device | `flutter drive --profile` with `traceAction` on the Timeline and Trends screens |

---

## E. Key findings

**Working today**
- Full offline pipeline: import or scan → AES-256-GCM file vault → ML Kit OCR → rule-based extraction and normalisation → SQLite/FTS5 → timeline, trends, grounded Q&A (deterministic), safety filter, visit-brief PDF. All 128 existing tests pass.

**Most promising metrics**
- Everything after OCR is **sub-millisecond to low-millisecond** on host: DB, trends, Q&A, PII scrubbing, safety filter, PDF export. That leaves plenty of headroom even after a 3–10× slowdown on a mid-range phone.

**Likely bottlenecks**
1. **ML Kit OCR plus PDF rasterisation.** Estimated 0.5–2 s per page, run sequentially, with `TextRecognizer` recreated for each page.
2. **Pure-Dart AES-GCM.** About 63 ms/MB on an M1, so multi-MB scans will be noticeable. Adding `cryptography_flutter` would use platform crypto.
3. **Gemini Nano, if enabled.** It opens and closes the model and session for every question, and first-token latency will dominate.

**Must validate on a real device**
- OCR, raster and end-to-end ingestion times; Gemini Nano availability and latency; memory peak for multi-page PDFs; Auto Backup behaviour (S2).

**Presentation caveats**
- Do not present "Gemma 4 (Local AI)" or "Cloud AI" answers as model output, or the golden-benchmark accuracy numbers as measured results. All three are templates or simulations in the current build.
