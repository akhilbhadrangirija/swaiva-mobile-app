# Swaiva — Master Implementation Plan & Execution Roadmap

**Document ID:** `SWAIVA-DOC-PLAN-v1.0`  
**Date:** November 2026  
**Status:** Completed & Fully Verified (Milestones 0–8)  

---

## 1. Execution Philosophy & Batched Delivery

Development is organized into phased, controlled implementation batches to guarantee architectural integrity, exhaustive unit and widget testing at each step, and compliance with the PRD invariants. All 8 milestones have been completed and verified with 59 passing tests and zero analyzer issues.

---

## 2. Implementation Milestones

### Milestone 0: Architecture, Planning & Reconnaissance (COMPLETED)
- [x] Full PRD reading and invariant extraction (`swaiva_phase_1_prd_agentic_source_of_truth.md`).
- [x] Environment and toolchain verification (Flutter 3.47.2, Dart 3.13.2, Android SDK 35).
- [x] Delivery of master architectural documents in `docs/`.
- [x] Production proposal submission for user review and approval.

---

### Milestone 1: Project Scaffolding & Foundation (COMPLETED)
- [x] `flutter create` scaffolding with package name `com.swaiva.app`.
- [x] Configure `pubspec.yaml` with vetted dependencies (Riverpod, go_router, fl_chart, cryptography, local_auth, etc.).
- [x] Setup `analysis_options.yaml` with strict null safety and linter rules.
- [x] Setup core app structure: `app/`, `core/`, `features/`, `shared/`.
- [x] Configure Material 3 theme (AppColors, AppTypography, AppTheme).
- [x] Setup declarative `go_router` with bottom navigation shell (Timeline, Trends, Ask & Prep) and Privacy Shield TopAppBar action.
- [x] Bundle `assets/data/biomarker_dictionary.json` covering 200+ Indian lab tests.
- [x] Configure Android `ACTION_SEND` and `ACTION_SEND_MULTIPLE` intent filters and `minSdk = 29 / targetSdk = 35`.
- [x] Verification: `flutter analyze` (0 issues), `flutter test` (all passed), and `dart format` (clean).

---

### Milestone 2: Security, Cryptography & Database Foundation (COMPLETED)
- [x] Implement `KeystoreProvider` for hardware-backed AES-256 master key derivation via Android Keystore / iOS Keychain.
- [x] Implement `EncryptedVault` using streaming AES-256-GCM binary encryption (`[nonce (12) + tag (16) + ciphertext]`) in app-private storage.
- [x] Implement `BiometricService` with 60-second background lock observer.
- [x] Implement `AppDatabase` using SQLite with `PRAGMA foreign_keys = ON;`, compound indexes (`idx_obs_canonical_date`), and cascade deletes.
- [x] Implement data models: `DocumentEntry`, `ObservationEntry`, `MedicationEntry`, `ClinicalEventEntry`, `CloudConsentEntry`.
- [x] Verification: `test/unit/security/encrypted_vault_test.dart` and `test/unit/database/database_test.dart` passing.

---

### Milestone 3: Ingestion Pipeline & Document Provenance Vault (FEAT-01) (COMPLETED)
- [x] Implement `DocumentVaultRepository` managing multi-source document ingestion (Camera, File picker, Share Sheet).
- [x] Implement decrypted streaming in memory with zero unencrypted disk footprint.
- [x] Implement comprehensive Data Export (`swaiva_export.json` + decrypted files).
- [x] Implement Cryptographic Vault Wipe (keys, encrypted binaries, and database records erased).
- [x] Implement Riverpod state providers for vault management and reactive document list.
- [x] Verification: `test/unit/vault/document_vault_repository_test.dart` passing.

---

### Milestone 4: OCR, Structured Extraction & Clinical Normalizer (FEAT-02) (COMPLETED)
- [x] Implement `BiomarkerDictionary` with 200+ Indian lab synonyms, unit normalization, and reference range parser.
- [x] Implement `OcrTokenVerifier` cross-verifying numeric values against OCR tokens (drops confidence to 0.40 & flags `NEEDS_REVIEW` on mismatch).
- [x] Implement `StructuredExtractionService` parsing multi-entity JSON extractions.
- [x] Build `ReviewScreen` human-in-the-loop value/unit editor for low-confidence observations.
- [x] Verification: `test/unit/normalizer/biomarker_dictionary_test.dart` and `ocr_token_verifier_test.dart` passing.

---

### Milestone 5: Personal Health Timeline & Longitudinal Trends (FEAT-03 & FEAT-04) (COMPLETED)
- [x] Build `TimelineScreen`: reverse-chronological grouped feed by Month/Year, filter chips, and keyword search.
- [x] Build `TimelineDocumentCard`: badges, summary tags, review triggers, and delete actions.
- [x] Implement `TrendCalculator`: grouping by `canonical_code` (count >= 2), point deltas, relative % change, out-of-range counts.
- [x] Build interactive `BiomarkerTrendChart` using `fl_chart` with reference range normal bands and tap-to-provenance navigation.
- [x] Verification: `test/unit/trends/trend_calculator_test.dart` passing.

---

### Milestone 6: Grounded Q&A, Appointment Brief & PDF Export (FEAT-05 & FEAT-06) (COMPLETED)
- [x] Implement `SafetyGuardrail` with 100% deflection of diagnostic, prescriptive, triage, and emergency queries.
- [x] Implement `GroundedQaService` enforcing structural separation of `source_facts` and `educational_explanation`.
- [x] Build `VisitBriefService` synthesizing abnormal trends, medications, clinical events, and 3-5 clarifying clinician questions.
- [x] Implement single-page vector A4 PDF export using `pdf` package with table layouts and zero network dependencies.
- [x] Verification: `test/unit/ai/safety_guardrail_test.dart` (30 adversarial evaluations) and `test/unit/appointment_prep/visit_brief_generator_test.dart` passing.

---

### Milestone 7: Visible Privacy Firewall & Cloud AI Gateway (FEAT-07) (COMPLETED)
- [x] Implement local `PiiScrubber` stripping Indian mobile numbers (`+91`), Aadhaar, MRN/UHID, emails, and PIN codes.
- [x] Implement blocking `DisclosureModal` showing destination badge, redacted count badges, and formatted JSON viewer.
- [x] Implement `CloudRelayClient` enforcing strict payload boundaries (<32 KB) and stateless Cloud Run endpoints.
- [x] Implement `AuditHistoryScreen` with immutable local audit ledger (`cloud_consent_logs`) and SHA-256 hashes.
- [x] Verification: `test/unit/security/pii_scrubber_test.dart` and `test/unit/privacy_firewall/privacy_firewall_test.dart` passing.

---

### Milestone 8: Full E2E Integration, Regression & PRD Compliance Verification (COMPLETED)
- [x] Wire all feature routes (`/provenance-viewer`, `/review-screen`, `/audit-history`) in `AppRouter`.
- [x] Implement full E2E offline pipeline test (`test/integration/offline_e2e_pipeline_test.dart`):
  ingest -> OCR extraction -> timeline -> trends -> Q&A -> A4 PDF export -> cascading deletion.
- [x] Implement strict monetization ban compliance unit test (`test/unit/compliance/monetization_ban_test.dart`) asserting zero billing/paywall dependencies or keywords.
- [x] Verify complete test suite: **59 tests passed, 0 failed**.
- [x] Verify static analyzer: **0 issues found**.
