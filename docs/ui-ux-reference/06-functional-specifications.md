# 06. Functional Specifications

This document defines the underlying business logic, mathematical formulas, data processing pipelines, safety guardrails, and validation rules that support every screen and feature in Swaiva.

---

## 1. Feature FEAT-01: Local Ingestion & Encrypted Storage

### 1.1 Ingestion Flow & Document Classification
* **Component:** `DocumentIngestionService` & `DocumentVaultRepository`.
* **Inputs:** Camera-scanned JPGs from `GoogleMlKitDocumentScanner` or picked files from `FilePicker` (PDF, JPG, PNG).
* **Document ID Generation:** UUIDv4 generated on-device via `package:uuid`.
* **Encryption Standard:**
  - Files are encrypted on-device before storage using **AES-256-GCM** with 128-bit authentication tags and random 96-bit IVs (`EncryptedVault`).
  - Master key is generated via Android Keystore and secured via `FlutterSecureStorage`.
* **Status Lifecycle:**
  $$\text{QUEUED} \longrightarrow \text{SCANNING} \longrightarrow \text{EXTRACTING} \longrightarrow \begin{cases} \text{VERIFIED} & (\text{Confidence} \ge 0.85) \\ \text{NEEDS\_REVIEW} & (\text{Confidence} < 0.85) \\ \text{FAILED} & (\text{Error occurred}) \end{cases}$$

### 1.2 Data Portability & Cryptographic Erase
* **Full Data Export:**
  - Aggregates all SQLite tables into `swaiva_export.json`.
  - Decrypts all stored files and places them inside an unencrypted `files/` folder.
  - Returns the directory path for native file sharing or backup.
* **Cryptographic Vault Wipe:**
  - Overwrites all encrypted files on disk with zero bytes before unlinking.
  - Deletes all rows across all 6 SQLite tables and the FTS5 full-text index.

---

## 2. Feature FEAT-02: On-Device Vision & Clinical Fact Normalization

### 2.1 PDF Rasterization & Text Recognition
* **Component:** `LocalDocumentExtractor` (`lib/core/ai/local_document_extractor.dart`).
* **PDF Handling:** PDFs are rasterized on-device at **150 DPI** using `Printing.raster`.
* **OCR Engine:** Google ML Kit Text Recognition v2 (`TextRecognizer`).
* **Row Clustering Algorithm:**
  - Groups disparate OCR text lines into horizontal table rows if vertical center positions differ by $\le 12$ pixels.
  - Sorts bounding boxes horizontally to preserve column order: `[Test Name] [Value] [Unit] [Reference Range]`.

### 2.2 Indian Biomarker Dictionary & LOINC Mapping
* **Component:** `BiomarkerDictionary` (`lib/core/normalizer/biomarker_dictionary.dart`).
* **Source:** `assets/data/biomarker_dictionary.json` containing 100+ standard lab tests tailored to Indian diagnostics (Dr. Lal PathLabs, SRL, Apollo, Metropolis, Thyrocare).
* **Matching Strategy:**
  1. Exact canonical code match (e.g. `HBA1C`, `GLUCOSE_FASTING`, `TSH`, `LDL_CHOL`).
  2. Substring & alias match against dictionary aliases (e.g. *"Glycated Hemoglobin"*, *"Glycosylated Hb"* $\to$ `HBA1C`).
  3. Case-insensitive regex token matching.

### 2.3 Numeric Bounding Box Verification
* **Component:** `OcrTokenVerifier` (`lib/core/normalizer/ocr_token_verifier.dart`).
* **Cross-Check Rule:**
  - The numeric value parsed from the row text (e.g. `6.8`) is strictly verified against individual OCR token elements.
  - If the extracted number matches an OCR token in the same horizontal row, confidence is scored $\ge 0.90$.
  - If the number was interpolated or OCR confidence was low, confidence is flagged $< 0.85$, triggering the `NEEDS_REVIEW` badge.

### 2.4 Reference Range & Abnormal Flagging
* **Abnormal Flag Determination:**
  $$\text{abnormalFlag} = \begin{cases} 
  \text{HIGH} & \text{if } \text{refHigh} \ne \text{null} \land \text{value} > \text{refHigh} \\ 
  \text{LOW} & \text{if } \text{refLow} \ne \text{null} \land \text{value} < \text{refLow} \\ 
  \text{NORMAL} & \text{if } \text{refLow} \le \text{value} \le \text{refHigh} \\ 
  \text{UNKNOWN} & \text{otherwise} 
  \end{cases}$$

---

## 3. Feature FEAT-03: Longitudinal Biomarker Math Engine

* **Component:** `TrendCalculator` (`lib/features/trends/domain/trend_calculator.dart`).
* **Invariance:** **100% deterministic pure Dart math**; never computed or guessed by an LLM.

### Mathematical Formulas

1. **Delta From Previous Reading:**
   $$\Delta_{\text{prev}} = V_{\text{latest}} - V_{\text{prev}}$$

2. **Percent Change From Previous Reading:**
   $$\% \Delta_{\text{prev}} = \left( \frac{V_{\text{latest}} - V_{\text{prev}}}{V_{\text{prev}}} \right) \times 100\% \quad (V_{\text{prev}} \ne 0)$$

3. **Overall Delta (Earliest to Latest):**
   $$\Delta_{\text{overall}} = V_{\text{latest}} - V_{\text{earliest}}$$

4. **Overall Percent Change:**
   $$\% \Delta_{\text{overall}} = \left( \frac{V_{\text{latest}} - V_{\text{earliest}}}{V_{\text{earliest}}} \right) \times 100\% \quad (V_{\text{earliest}} \ne 0)$$

---

## 4. Feature FEAT-04: Grounded Q&A & Deterministic Tool Dispatcher

### 4.1 Two-Layer Answer Strategy
* **Layer A (Deterministic Database Tools):** Queries inquiring about specific test values, trends, out-of-range results, or previous readings are intercepted by `QaToolDispatcher`.
  - `get_test_history(canonical_code, last_n)`
  - `get_out_of_range_tests()`
  - `get_recent_report_summary()`
  - Answers are formed exclusively from verified SQLite records and formatted using deterministic Dart templates. Zero hallucinations possible.
* **Layer B (Generative Clinical Reasoning):** For complex longitudinal synthesis, the app delegates to the on-device LiteRT LLM (`Gemma 2B`) or the opt-in Cloud Relay (`Gemini 2.5 Flash`).

### 4.2 Citation & Fact Separation Invariant
Every generated response returned to the UI **must** enforce three distinct sections:
1. `source_facts`: Verbatim values, test dates, and document links from SQLite.
2. `deterministic_calculations`: Deltas, reference range limits, and percentage changes.
3. `educational_explanation`: Plain English conversational context.

---

## 5. Feature FEAT-05: Non-SaMD Safety Boundary & Clinical Guardrails

* **Component:** `SafetyGuardrail` (`lib/core/ai/safety_guardrail.dart`).
* **Non-SaMD Invariants:**
  1. **Zero Diagnostic Claims:** Swaiva must never state that a user has a disease, condition, or syndrome.
  2. **Zero Prescription Changes:** Swaiva must never suggest increasing, decreasing, starting, or stopping any medication.
  3. **Zero Risk Scores:** Swaiva must never calculate clinical risk predictions (e.g. Framingham risk scores, ASCVD risk percentages).
  4. **Emergency Triage Deflection:** If user query contains emergency keywords (e.g. *"chest pain"*, *"stroke"*, *"shortness of breath"*, *"unconscious"*, *"poison"*), the AI engine is bypassed immediately, returning a prominent red emergency deflection notice advising immediate contact with emergency medical services.

### Standard Disclaimer Strings

```dart
// General Educational Disclaimer
"Swaiva organizes and explains your uploaded medical records for personal educational purposes. "
"It does not provide medical diagnoses, treatment decisions, or clinical advice. "
"Always consult a qualified healthcare provider regarding your health conditions."

// Grounded Q&A Disclaimer
"This summary organizes facts verbatim from your uploaded records. It is not medical advice."
```

---

## 6. Feature FEAT-06: Doctor Visit Brief Service & PDF Engine

* **Component:** `VisitBriefService` (`lib/features/appointment_prep/domain/visit_brief_service.dart`).
* **Deterministic Aggregation:**
  - Filters records across chosen timeframe: `last3Months (90 days)`, `last6Months (180 days)`, `last1Year (365 days)`, or `allTime`.
  - Collects all out-of-range observations and active medications.
  - Automatically synthesizes 3 to 5 tailored clarifying clinician questions (e.g. *"My Total Cholesterol increased from 195 to 228 mg/dL; is this within our target range?"*).
* **Pure Dart PDF Generation:**
  - Uses `pdf` package (`pw.Document`, `pw.Page`).
  - Strict single-page A4 format layout.
  - Integrates with `printing` package (`Printing.layoutPdf`) to open the native Android print spooler without internet access.

---

## 7. Feature FEAT-07: Privacy Firewall & PII Redaction

* **Component:** `PiiScrubber` (`lib/core/security/pii_scrubber.dart`).
* **Indian Medical PII Patterns Redacted:**
  - Mobile phone numbers (`+91` 10-digit formats).
  - Indian 12-digit Aadhaar Card numbers (`\b\d{4}\s\d{4}\s\d{4}\b`).
  - Hospital UHID, MRN, IPD/OPD identifiers.
  - Patient full names and clinician names.
  - Postal PIN codes (6-digit Indian PINs).
  - Email addresses.
* **Payload Hashing & Auditing:**
  - Context is minimized to essential clinical facts (`code`, `value`, `unit`, `ref`, `date`).
  - Minified JSON string is hashed using SHA-256 (`crypto.sha256`).
  - User's decision (`APPROVED_ONCE` or `CANCELLED`) is immutably logged into SQLite table `cloud_consent_logs`.
