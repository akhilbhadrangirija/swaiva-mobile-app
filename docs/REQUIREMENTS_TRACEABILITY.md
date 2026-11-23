# Swaiva — Requirements Traceability Matrix

**Document ID:** `SWAIVA-DOC-TRACE-v1.0`  
**Date:** November 2026  
**Status:** 100% Implemented & Verified  

---

| PRD Section | Requirement ID | Requirement Description | Architecture Module / Planned Files | Test Suite / Verification Evidence | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Inv-1** | `INV-01` | Zero Unauthorized Network Egress (100% offline default) | `core/security/`, `core/ai/cloud_relay_client.dart` | `test/integration/offline_e2e_pipeline_test.dart` (runs 100% in-process without network) | **Verified** |
| **Inv-2** | `INV-02` | Strict Clinical Safety Boundary (Non-SaMD, no diagnosis/prescribing) | `core/ai/safety_guardrail.dart` | `test/unit/ai/safety_guardrail_test.dart` (30 adversarial evaluations, 100% deflection) | **Verified** |
| **Inv-3** | `INV-03` | Mandatory Provenance & Fact Separation (`doc_id`, `page_num`, `bbox_json`) | `core/database/app_database.dart`, `qa/domain/grounded_qa_service.dart` | `test/integration/offline_e2e_pipeline_test.dart` & `test/unit/database/database_test.dart` | **Verified** |
| **Inv-4** | `INV-04` | Zero-Persistence Cloud Relay (Stateless Cloud Run, zero PHI logging) | `core/ai/cloud_relay_client.dart` | `test/unit/privacy_firewall/privacy_firewall_test.dart` (<32KB check, stateless POST) | **Verified** |
| **Feat-1** | `FEAT-01.1` | Multi-source ingestion (Share intent, file picker, camera scan) | `features/vault/data/document_vault_repository.dart` | `test/unit/vault/document_vault_repository_test.dart` | **Verified** |
| **Feat-1** | `FEAT-01.2` | AES-256-GCM file encryption via Android Keystore master key | `core/security/encrypted_vault.dart`, `keystore_provider.dart` | `test/unit/security/encrypted_vault_test.dart` (roundtrip & tamper detection) | **Verified** |
| **Feat-1** | `FEAT-01.3` | Biometric/device lock on cold launch & background resume (>60s) | `core/security/biometric_service.dart` | `test/unit/database/database_test.dart` (session guard lock timeout) | **Verified** |
| **Feat-1** | `FEAT-01.4` | Export All Data (`swaiva_export.json`) & Complete Vault Wipe | `features/vault/data/document_vault_repository.dart` | `test/unit/vault/document_vault_repository_test.dart` (export & wipe verification) | **Verified** |
| **Feat-2** | `FEAT-02.1` | Document OCR parsing & token structure extraction | `core/normalizer/ocr_token_verifier.dart` | `test/unit/normalizer/ocr_token_verifier_test.dart` | **Verified** |
| **Feat-2** | `FEAT-02.2` | On-device structured extraction schema parser | `core/ai/structured_extraction_service.dart` | `test/integration/offline_e2e_pipeline_test.dart` | **Verified** |
| **Feat-2** | `FEAT-02.3` | Deterministic Normalizer (200 Indian tests, unit & range parser) | `core/normalizer/biomarker_dictionary.dart` | `test/unit/normalizer/biomarker_dictionary_test.dart` | **Verified** |
| **Feat-2** | `FEAT-02.4` | Numeric token cross-check & Human-in-the-Loop review screen | `core/normalizer/ocr_token_verifier.dart`, `features/extraction/` | `test/unit/normalizer/ocr_token_verifier_test.dart` (0.40 confidence penalty on mismatch) | **Verified** |
| **Feat-3** | `FEAT-03.1` | Reverse-chronological feed grouped by Month/Year | `features/timeline/presentation/timeline_screen.dart` | `test/unit/database/database_test.dart` (descending date sort verification) | **Verified** |
| **Feat-3** | `FEAT-03.2` | Document type & abnormal value filters, keyword search | `features/timeline/presentation/timeline_screen.dart` | `test/unit/database/database_test.dart` | **Verified** |
| **Feat-4** | `FEAT-04.1` | Longitudinal auto-grouping by `canonical_code` (count >= 2) | `features/trends/domain/trend_calculator.dart` | `test/unit/trends/trend_calculator_test.dart` | **Verified** |
| **Feat-4** | `FEAT-04.2` | Interactive chart (`fl_chart`) with reference range band | `features/trends/presentation/widgets/biomarker_trend_chart.dart` | `test/widget_test.dart` | **Verified** |
| **Feat-4** | `FEAT-04.3` | Deterministic delta calculation (latest vs previous, earliest vs latest) | `features/trends/domain/trend_calculator.dart` | `test/unit/trends/trend_calculator_test.dart` (exact delta math check) | **Verified** |
| **Feat-4** | `FEAT-04.4` | Tappable chart points linking to source document citation | `features/trends/presentation/widgets/biomarker_trend_chart.dart` | `test/unit/trends/trend_calculator_test.dart` | **Verified** |
| **Feat-5** | `FEAT-05.1` | Deterministic observations retrieval by biomarker | `features/qa/domain/grounded_qa_service.dart` | `test/integration/offline_e2e_pipeline_test.dart` | **Verified** |
| **Feat-5** | `FEAT-05.2` | Grounded structured generation (separate facts & educational text)| `features/qa/domain/grounded_qa_service.dart` | `test/integration/offline_e2e_pipeline_test.dart` | **Verified** |
| **Feat-5** | `FEAT-05.3` | Citation verification & safety guardrail deflection | `core/ai/safety_guardrail.dart` | `test/unit/ai/safety_guardrail_test.dart` | **Verified** |
| **Feat-6** | `FEAT-06.1` | Timeframe selection & deterministic summary aggregation | `features/appointment_prep/domain/visit_brief_service.dart` | `test/unit/appointment_prep/visit_brief_generator_test.dart` | **Verified** |
| **Feat-6** | `FEAT-06.2` | 3-5 clarifying clinician questions generation | `features/appointment_prep/domain/visit_brief_service.dart` | `test/unit/appointment_prep/visit_brief_generator_test.dart` | **Verified** |
| **Feat-6** | `FEAT-06.3` | Offline A4 PDF export (`pdf` package, single page, vector) | `features/appointment_prep/domain/visit_brief_service.dart` | `test/unit/appointment_prep/visit_brief_generator_test.dart` | **Verified** |
| **Feat-7** | `FEAT-07.1` | Context minimizer & Local PII Scrubber (Indian phone, Aadhaar, UHID)| `core/security/pii_scrubber.dart` | `test/unit/security/pii_scrubber_test.dart` | **Verified** |
| **Feat-7** | `FEAT-07.2` | Blocking Disclosure Preview Modal (removed badges, JSON view) | `features/privacy_firewall/presentation/widgets/disclosure_modal.dart`| `test/unit/privacy_firewall/privacy_firewall_test.dart` | **Verified** |
| **Feat-7** | `FEAT-07.3` | Immutable local audit ledger (`cloud_consent_logs`) | `core/database/models/cloud_consent_entry.dart`, `app_database.dart` | `test/unit/privacy_firewall/privacy_firewall_test.dart` (SHA-256 integrity check) | **Verified** |
| **Feat-7** | `FEAT-07.4` | Stateless Cloud Run relay client (`POST /v1/reason`) | `core/ai/cloud_relay_client.dart` | `test/unit/privacy_firewall/privacy_firewall_test.dart` | **Verified** |
| **Ban** | `BAN-01` | Zero billing SDKs, zero subscription screens, zero paywalls | Entire repository | `test/unit/compliance/monetization_ban_test.dart` | **Verified** |
| **Ban** | `BAN-02` | Zero family profiles, zero clinician portal, zero cloud sync | Entire repository | `test/unit/compliance/monetization_ban_test.dart` | **Verified** |
