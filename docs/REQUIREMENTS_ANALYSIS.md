# Swaiva — Requirements Analysis & Backlog Decomposition

**Document ID:** `SWAIVA-DOC-REQ-v1.0`  
**Date:** November 2026  
**Status:** Approved for Architecture & Planning  

---

## 1. Scope Boundary

### 1.1 In-Scope (Phase 1)
- **FEAT-01:** Encrypted Local Vault & Multi-Source Ingestion (PDFs, Images, Camera Scan, Share Intent).
- **FEAT-02:** Deterministic OCR, Structured Extraction, Normalization, & Human-in-the-Loop Review.
- **FEAT-03:** Unified Personal Health Timeline (Reverse-chronological feed, filters, search).
- **FEAT-04:** Longitudinal Biomarker Comparison (Interactive trends, reference bands, deterministic deltas).
- **FEAT-05:** Cited Conversational Search & Q&A (Hybrid SQL + vector semantic search, grounded structured response, safety post-processor).
- **FEAT-06:** Appointment Preparation Brief (Timeframe aggregation, clinician questions, offline A4 PDF export).
- **FEAT-07:** Visible Privacy Firewall & Cloud AI Gateway (Context minimizer, PII scrubber, blocking disclosure modal, immutable consent ledger).

### 1.2 Excluded Scope (Strictly Forbidden in Phase 1)
- Monetization, billing SDKs (Google Play Billing, Stripe, Razorpay), subscription tiers, or paywalls.
- Multi-user / family / caregiver profiles.
- Clinician web portals or public sharing links.
- ABDM / ABHA (Ayushman Bharat Digital Mission) network integration.
- Android Health Connect or Apple Health background sync.
- Cloud storage backup or multi-device account sync.

---

## 2. Detailed Feature Breakdown

### FEAT-01: Encrypted Local Vault & Multi-Source Ingestion
- **Priority:** P0 (Foundational)
- **User Journey:** User shares lab report from WhatsApp or takes photos of physical paper reports -> document encrypted into private vault -> metadata indexed into SQLCipher -> background processing queued.
- **Key Requirements:**
  - `ACTION_SEND` and `ACTION_SEND_MULTIPLE` intent handlers for `application/pdf` and `image/*`.
  - In-app document scanner using ML Kit Document Scanner.
  - File picker for local device files.
  - AES-256-GCM file encryption using master key derived from Android Keystore.
  - Biometric app lock (`local_auth`) on cold start and background resume after 60s timeout.
  - Export All Data (`swaiva_export.json` + decrypted source files).
  - Document Deletion and Complete Vault Wipe (cryptographic erase).
- **Acceptance Criteria:**
  - 100% offline ingestion under 1 second per document.
  - Zero plaintext files or SQLite tables visible on disk.

---

### FEAT-02: Deterministic OCR, Structured Extraction & Normalization
- **Priority:** P0 (Core Processing)
- **User Journey:** Background worker renders PDF pages to bitmaps -> runs ML Kit Text Recognition -> passes OCR tokens to on-device LLM with strict JSON schema -> deterministic normalizer maps test aliases to LOINC-like codes -> cross-checks numbers against OCR text -> flags low confidence as `NEEDS_REVIEW` -> user can inspect and correct values.
- **Key Requirements:**
  - High-DPI PDF page rendering (200-300 DPI) using background worker.
  - ML Kit Text Recognition v2 extracting text blocks, lines, and bounding boxes `[left, top, right, bottom]` normalized to `[0.0, 1.0]`.
  - Structured extraction schema: `doc_type`, `observations`, `medications`, `clinical_events`.
  - Local `biomarker_dictionary.json` covering 200+ Indian lab tests (HbA1c, Lipid profile, CBC, Thyroid, LFT, KFT, Vitamin D/B12).
  - Deterministic normalizer: alias matching, unit standardization, reference range parsing.
  - Numeric verification: `value_numeric` must match an OCR token, or confidence drops to `0.40` and flags `NEEDS_REVIEW`.
  - Human-in-the-Loop review screen with cropped source image region and editable fields.
- **Acceptance Criteria:**
  - Extraction executes completely in Airplane Mode.
  - Tapping any extracted observation opens source document viewer scrolled to exact page with highlight rectangle on bounding box.

---

### FEAT-03: Unified Personal Health Timeline
- **Priority:** P1 (Core UX)
- **User Journey:** User navigates to Timeline tab -> views unified reverse-chronological feed grouped by Month/Year -> filters by doc type or abnormal values -> searches by keyword.
- **Key Requirements:**
  - Reverse-chronological grouped feed.
  - Cards displaying: Title, Provider, Report Date, Doc Type badge, Observation/Medication counters, Abnormal highlights.
  - Filter chips: `All`, `Lab Reports`, `Prescriptions`, `Discharge Summaries`, `Abnormal Values Only`.
  - Fast search across document metadata and extracted clinical tokens.
- **Acceptance Criteria:**
  - Correct chronological sorting regardless of import order.
  - Instant filter response (< 50ms).

---

### FEAT-04: Longitudinal Biomarker Comparison
- **Priority:** P1 (Core Analytics)
- **User Journey:** User switches to Trends tab -> sees auto-grouped biomarker cards (where `count >= 2`) -> selects a biomarker (e.g., HbA1c) -> inspects interactive trend line chart with reference range band -> reviews calculated deltas -> taps data points to view source citations.
- **Key Requirements:**
  - Auto-grouping of observations by `canonical_code`.
  - Interactive line/scatter chart (`fl_chart`) plotting values over timestamp.
  - Shaded reference range zone (`ref_range_low` to `ref_range_high`).
  - Deterministic metrics: latest vs. previous (absolute and relative % change), earliest vs. latest.
  - Point-to-source interactive citation linking.
- **Acceptance Criteria:**
  - Displays accurate mathematical deltas without LLM hallucinations.
  - Every chart point links directly to its source PDF page and bounding box.

---

### FEAT-05: Cited Conversational Search & Q&A
- **Priority:** P1 (Core Intelligence)
- **User Journey:** User asks *"What was my last LDL?"* or *"Have my thyroid levels changed?"* -> hybrid search retrieves relevant records -> on-device LLM formulates structured response -> citation validator verifies observation foreign keys -> safety post-processor checks for prescriptive language -> UI renders facts, calculations, and educational context in separate cards.
- **Key Requirements:**
  - Hybrid retrieval: deterministic SQL queries + local semantic vector cosine similarity.
  - Structured prompt schema enforcing separation of `source_facts`, `educational_explanation`, and `safety_disclaimer`.
  - Citation validator: drops any fact lacking valid `observation_id` or `document_id`.
  - Deterministic safety filter: blocks diagnostic/prescriptive phrases (`"you have"`, `"take"`, `"stop"`).
  - Tappable citation chips opening Document Provenance Sheet.
- **Acceptance Criteria:**
  - Zero hallucinations of unrecorded lab values.
  - 100% adherence to educational non-diagnostic disclaimer.

---

### FEAT-06: Appointment Preparation Brief
- **Priority:** P2 (Utility)
- **User Journey:** User prepares for doctor consultation -> selects timeframe (3m, 6m, 1y) -> reviews aggregated abnormal markers, current meds, clinical events -> reviews suggested clarifying questions -> exports single-page A4 PDF or prints directly.
- **Key Requirements:**
  - Timeframe selector and manual document picker.
  - Deterministic clinical summary generation.
  - 3-5 clarifying clinician questions.
  - Opt-in "Generate Deeper Brief with Cloud AI" routed through Privacy Firewall (`FEAT-07`).
  - Offline A4 PDF generation using Flutter `pdf` + `printing` libraries.
- **Acceptance Criteria:**
  - Generates clean, publication-quality A4 PDF with exact source citations.

---

### FEAT-07: Visible Privacy Firewall & Cloud AI Gateway
- **Priority:** P0 (Security & Trust)
- **User Journey:** User requests an advanced query or cloud brief -> local PII scrubber removes names, phones, Aadhaar/UHID, addresses -> blocking modal presents sanitized JSON payload, removed fields badge, and destination -> user taps "Approve & Send Once" -> request dispatched to stateless Cloud Run relay -> response returned -> decision logged in immutable local audit ledger.
- **Key Requirements:**
  - Local-first default: Zero cloud egress without explicit user consent.
  - PII scrubber: regex for 10-digit Indian phone numbers (+91), Aadhaar numbers, UHID/MRN, email addresses, names.
  - Blocking Disclosure Modal displaying exact outbound JSON.
  - User options: "Approve & Send Once" vs. "Cancel".
  - Audit logging to `cloud_consent_logs` table (timestamp, intent, payload SHA-256, user decision).
  - Cloud Run client targeting `POST /v1/reason` with Bearer App Check / App Attest token.
- **Acceptance Criteria:**
  - Tapping "Cancel" results in zero network packets and logs `CANCELLED`.
  - Zero PII leaks in outbound payloads.
