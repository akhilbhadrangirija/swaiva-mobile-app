# Swaiva — Data Models & API Contracts Specification

**Document ID:** `SWAIVA-DOC-API-v1.0`  
**Date:** November 2026  
**Status:** Approved  

---

## 1. Local Encrypted Database Schemas (Drift / SQLCipher)

### 1.1 `documents` Table
```sql
CREATE TABLE documents (
    id TEXT PRIMARY KEY NOT NULL,              -- UUIDv4
    title TEXT NOT NULL,                     -- User-editable or auto-inferred title
    doc_type TEXT NOT NULL,                  -- ENUM: LAB_REPORT, PRESCRIPTION, DISCHARGE_SUMMARY, IMAGING, OTHER
    encrypted_file_path TEXT NOT NULL,       -- Relative path inside app encrypted files dir
    mime_type TEXT NOT NULL,                 -- application/pdf, image/jpeg, image/png
    page_count INTEGER NOT NULL DEFAULT 1,
    provider_name TEXT,                      -- e.g., "Dr. Lal PathLabs", "Thyrocare"
    report_date INTEGER,                     -- Epoch millis (nullable if undetected)
    imported_at INTEGER NOT NULL,            -- Epoch millis
    processing_status TEXT NOT NULL,         -- ENUM: QUEUED, SCANNING, EXTRACTING, NEEDS_REVIEW, VERIFIED, FAILED
    error_message TEXT
);
```

### 1.2 `observations` Table
```sql
CREATE TABLE observations (
    id TEXT PRIMARY KEY NOT NULL,              -- UUIDv4
    doc_id TEXT NOT NULL,                    -- FK -> documents.id (ON DELETE CASCADE)
    canonical_code TEXT NOT NULL,            -- e.g., "HBA1C", "LDL_CHOL", "VIT_D_25OH", "TSH"
    raw_test_name TEXT NOT NULL,             -- Verbatim text from report
    value_numeric REAL,                      -- Parsed float value (e.g., 6.8)
    value_text TEXT NOT NULL,                -- Raw string value (e.g., "6.8", "Negative")
    unit TEXT,                               -- Standardized unit (e.g., "%", "mg/dL", "ng/mL")
    ref_range_low REAL,                      -- Parsed lower bound (nullable)
    ref_range_high REAL,                     -- Parsed upper bound (nullable)
    ref_range_raw TEXT,                      -- Verbatim reference range string (e.g., "4.0 - 5.6")
    abnormal_flag TEXT NOT NULL,             -- ENUM: NORMAL, HIGH, LOW, ABNORMAL, UNKNOWN
    observed_at INTEGER NOT NULL,            -- Epoch millis (falls back to document report_date)
    page_num INTEGER NOT NULL,               -- 1-indexed page number
    bbox_json TEXT NOT NULL,                 -- JSON array [left, top, right, bottom] normalized 0.0..1.0
    confidence REAL NOT NULL,                -- 0.0 to 1.0
    is_user_verified INTEGER NOT NULL DEFAULT 0 -- 1 if user reviewed/corrected
);
CREATE INDEX idx_obs_canonical_date ON observations(canonical_code, observed_at DESC);
```

### 1.3 `medications` Table
```sql
CREATE TABLE medications (
    id TEXT PRIMARY KEY NOT NULL,
    doc_id TEXT NOT NULL,                    -- FK -> documents.id (ON DELETE CASCADE)
    drug_name_raw TEXT NOT NULL,             -- Verbatim brand/drug name
    generic_name TEXT,                       -- Normalized molecule if identified
    dosage TEXT,                             -- e.g., "500 mg"
    frequency TEXT,                          -- e.g., "1-0-1", "Once daily after food"
    duration_days INTEGER,
    prescribed_at INTEGER NOT NULL,
    page_num INTEGER NOT NULL,
    bbox_json TEXT NOT NULL,
    confidence REAL NOT NULL,
    is_user_verified INTEGER NOT NULL DEFAULT 0
);
```

### 1.4 `clinical_events` Table
```sql
CREATE TABLE clinical_events (
    id TEXT PRIMARY KEY NOT NULL,
    doc_id TEXT NOT NULL,                    -- FK -> documents.id (ON DELETE CASCADE)
    event_type TEXT NOT NULL,                -- ENUM: FINDING, IMPRESSION, PROCEDURE, FOLLOW_UP
    summary_text TEXT NOT NULL,
    event_date INTEGER NOT NULL,
    page_num INTEGER NOT NULL,
    bbox_json TEXT NOT NULL,
    confidence REAL NOT NULL
);
```

### 1.5 `cloud_consent_logs` Table
```sql
CREATE TABLE cloud_consent_logs (
    id TEXT PRIMARY KEY NOT NULL,
    timestamp INTEGER NOT NULL,
    destination_provider TEXT NOT NULL,      -- e.g., "Google Cloud Run -> Gemini Flash"
    query_intent TEXT NOT NULL,              -- e.g., "VISIT_BRIEF_GENERATION", "COMPLEX_QA"
    disclosed_fields_json TEXT NOT NULL,     -- Exact sanitized JSON payload approved by user
    payload_sha256 TEXT NOT NULL,            -- SHA-256 hash of outbound request body
    user_decision TEXT NOT NULL              -- ENUM: APPROVED_ONCE, CANCELLED
);
```

---

## 2. On-Device Structured Extraction Contract

The on-device LLM (Gemini Nano / Gemma) prompt enforces strict JSON output matching this schema:

```json
{
  "doc_type": "LAB_REPORT | PRESCRIPTION | DISCHARGE_SUMMARY | IMAGING | OTHER",
  "provider_name": "string | null",
  "report_date": "YYYY-MM-DD | null",
  "observations": [
    {
      "raw_test_name": "string",
      "value_numeric": 6.8,
      "value_text": "6.8",
      "unit": "string | null",
      "ref_range_raw": "string | null",
      "page_num": 1,
      "bbox": [0.12, 0.34, 0.45, 0.36],
      "confidence": 0.95
    }
  ],
  "medications": [
    {
      "drug_name_raw": "string",
      "generic_name": "string | null",
      "dosage": "string | null",
      "frequency": "string | null",
      "duration_days": 10,
      "page_num": 1,
      "bbox": [0.12, 0.50, 0.60, 0.53],
      "confidence": 0.92
    }
  ],
  "clinical_events": [
    {
      "event_type": "FINDING | IMPRESSION | PROCEDURE | FOLLOW_UP",
      "summary_text": "string",
      "page_num": 1,
      "bbox": [0.10, 0.70, 0.85, 0.75],
      "confidence": 0.88
    }
  ]
}
```

---

## 3. Cited Q&A Response Contract

```json
{
  "source_facts": [
    {
      "statement": "HbA1c was 6.8% on 14 Feb 2026 (Dr. Lal PathLabs)",
      "observation_id": "uuid-1234",
      "document_id": "uuid-5678",
      "page_num": 1
    }
  ],
  "calculated_trend": {
    "biomarker_code": "HBA1C",
    "previous_value": 7.2,
    "current_value": 6.8,
    "delta_absolute": -0.4,
    "delta_relative_percent": -5.55
  },
  "educational_explanation": "HbA1c reflects average blood sugar levels over the past 2 to 3 months...",
  "uncertainty_note": null,
  "safety_disclaimer": "This summary organizes information from your uploaded records for educational purposes and is not medical advice."
}
```

---

## 4. Cloud Run Stateless Relay API Contract

### Endpoint
`POST /v1/reason`

### Headers
```http
Content-Type: application/json
Authorization: Bearer <Firebase-App-Check-or-Attest-Token>
X-Request-Id: <UUIDv4>
```

### Outbound Request Body Contract (Strictly Sanitized Context)
```json
{
  "request_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "intent": "VISIT_BRIEF | COMPLEX_QA",
  "minimized_context": {
    "demographics": {
      "age_bracket": "30-39",
      "sex": "F"
    },
    "observations": [
      {
        "code": "HBA1C",
        "value": 6.8,
        "unit": "%",
        "ref": "4.0-5.6",
        "date": "2026-02-14"
      }
    ],
    "medications": [
      {
        "generic": "Metformin",
        "dosage": "500 mg",
        "date": "2026-02-14"
      }
    ]
  },
  "user_prompt": "Summarize key trends and suggest 4 questions for my endocrinologist."
}
```

### Server Response Body Contract
```json
{
  "request_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "summary": "Observation summary without medical advice...",
  "suggested_questions": [
    "My HbA1c decreased from 7.2% to 6.8% over the last 6 months; should we maintain the current lifestyle plan?"
  ],
  "safety_disclaimer": "This summary is educational only and does not constitute a medical diagnosis or treatment recommendation."
}
```
