# 08. API and Data Mapping

This document provides complete technical specifications for Swaiva's local SQLite database schemas, Data Access Objects (DAOs), entity models, state management providers, and the external stateless Google Cloud Run Relay API contract.

---

## 1. Local Persistence: SQLite Database Architecture

* **Database Engine:** SQLite 3 (`package:sqlite3/sqlite3.dart`) with foreign key enforcement (`PRAGMA foreign_keys = ON`).
* **Database File:** `swaiva_vault.db` located inside the device's application documents directory (`getApplicationDocumentsDirectory()`).
* **Testing Fallback:** Seamless in-memory SQLite fallback (`sqlite3.openInMemory()`) for desktop, test, and CI runners.

### Entity-Relationship Diagram

```mermaid
erDiagram
    DOCUMENTS ||--o{ OBSERVATIONS : "contains (1:N)"
    DOCUMENTS ||--o{ MEDICATIONS : "contains (1:N)"
    DOCUMENTS ||--o{ CLINICAL_EVENTS : "contains (1:N)"
    DOCUMENTS ||--o{ OCR_FTS : "indexes (1:N)"
    CHAT_MESSAGES ||--o{ OBSERVATIONS : "cites"

    DOCUMENTS {
        text id PK "UUIDv4"
        text title "User or inferred title"
        text doc_type "LAB_REPORT, PRESCRIPTION, DISCHARGE, IMAGING, OTHER"
        text encrypted_file_path "docs/{id}.enc"
        text mime_type "application/pdf, image/jpeg, image/png"
        integer page_count "Total page count"
        text provider_name "Laboratory / Hospital name"
        integer report_date "Epoch millis (nullable)"
        integer imported_at "Epoch millis"
        text processing_status "QUEUED, SCANNING, EXTRACTING, NEEDS_REVIEW, VERIFIED, FAILED"
        text error_message "Failure explanation"
    }

    OBSERVATIONS {
        text id PK "UUIDv4"
        text doc_id FK "FK -> documents.id ON DELETE CASCADE"
        text canonical_code "LOINC-like code (HBA1C, LDL, etc.)"
        text raw_test_name "Verbatim report test string"
        real value_numeric "Parsed float value"
        text value_text "Raw string value"
        text unit "Standardized unit (mg/dL, %)"
        real ref_range_low "Lower normal bound"
        real ref_range_high "Upper normal bound"
        text ref_range_raw "Verbatim reference range string"
        text abnormal_flag "NORMAL, HIGH, LOW, ABNORMAL, UNKNOWN"
        integer observed_at "Epoch millis"
        integer page_num "1-indexed page"
        text bbox_json "[left, top, right, bottom] 0.0..1.0"
        real confidence "Confidence score 0.0 to 1.0"
        integer is_user_verified "1 if corrected by user"
    }

    MEDICATIONS {
        text id PK "UUIDv4"
        text doc_id FK "FK -> documents.id ON DELETE CASCADE"
        text drug_name_raw "Verbatim drug name"
        text generic_name "Standardized molecule"
        text dosage "Dosage string (e.g. 500 mg)"
        text frequency "Frequency (e.g. Twice daily)"
        integer duration_days "Duration in days"
        integer prescribed_at "Epoch millis"
        integer page_num "1-indexed page"
        text bbox_json "[left, top, right, bottom]"
        real confidence "0.0 to 1.0"
        integer is_user_verified "1 if verified"
    }

    CLINICAL_EVENTS {
        text id PK "UUIDv4"
        text doc_id FK "FK -> documents.id ON DELETE CASCADE"
        text event_type "SURGERY, CONSULTATION, VACCINATION, ADMISSION"
        text summary_text "Clinical description"
        integer event_date "Epoch millis"
        integer page_num "1-indexed page"
        text bbox_json "[left, top, right, bottom]"
        real confidence "0.0 to 1.0"
    }

    CLOUD_CONSENT_LOGS {
        text id PK "UUIDv4"
        integer timestamp "Epoch millis"
        text destination_provider "Server identifier"
        text query_intent "COMPLEX_QA, VISIT_BRIEF"
        text disclosed_fields_json "Sanitized JSON payload"
        text payload_sha256 "SHA-256 fingerprint"
        text user_decision "APPROVED_ONCE, CANCELLED"
    }

    OCR_FTS {
        text doc_id "Document reference"
        integer page_num "1-indexed page"
        text raw_text "Raw OCR token string"
    }

    CHAT_MESSAGES {
        text id PK "UUIDv4"
        text session_id "Session identifier"
        text role "user, assistant, system"
        text content "Message text content"
        text engine_type "Engine identifier"
        text citations_json "Serialized CitedFact list"
        text trend_json "Serialized BiomarkerTrendSummary"
        integer created_at "Epoch millis"
        integer latency_ms "Inference duration"
        integer is_deflected "1 if safety deflected"
    }
```

---

## 2. Table Schemas & Indices

```sql
-- 1. Documents Table
CREATE TABLE IF NOT EXISTS documents (
  id TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL,
  doc_type TEXT NOT NULL,
  encrypted_file_path TEXT NOT NULL,
  mime_type TEXT NOT NULL,
  page_count INTEGER NOT NULL DEFAULT 1,
  provider_name TEXT,
  report_date INTEGER,
  imported_at INTEGER NOT NULL,
  processing_status TEXT NOT NULL,
  error_message TEXT
);

-- 2. Observations Table & Longitudinal Index
CREATE TABLE IF NOT EXISTS observations (
  id TEXT PRIMARY KEY NOT NULL,
  doc_id TEXT NOT NULL,
  canonical_code TEXT NOT NULL,
  raw_test_name TEXT NOT NULL,
  value_numeric REAL,
  value_text TEXT NOT NULL,
  unit TEXT,
  ref_range_low REAL,
  ref_range_high REAL,
  ref_range_raw TEXT,
  abnormal_flag TEXT NOT NULL,
  observed_at INTEGER NOT NULL,
  page_num INTEGER NOT NULL,
  bbox_json TEXT NOT NULL,
  confidence REAL NOT NULL,
  is_user_verified INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_obs_canonical_date ON observations(canonical_code, observed_at DESC);

-- 3. Medications Table
CREATE TABLE IF NOT EXISTS medications (
  id TEXT PRIMARY KEY NOT NULL,
  doc_id TEXT NOT NULL,
  drug_name_raw TEXT NOT NULL,
  generic_name TEXT,
  dosage TEXT,
  frequency TEXT,
  duration_days INTEGER,
  prescribed_at INTEGER NOT NULL,
  page_num INTEGER NOT NULL,
  bbox_json TEXT NOT NULL,
  confidence REAL NOT NULL,
  is_user_verified INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE
);

-- 4. Clinical Events Table
CREATE TABLE IF NOT EXISTS clinical_events (
  id TEXT PRIMARY KEY NOT NULL,
  doc_id TEXT NOT NULL,
  event_type TEXT NOT NULL,
  summary_text TEXT NOT NULL,
  event_date INTEGER NOT NULL,
  page_num INTEGER NOT NULL,
  bbox_json TEXT NOT NULL,
  confidence REAL NOT NULL,
  FOREIGN KEY (doc_id) REFERENCES documents (id) ON DELETE CASCADE
);

-- 5. Cloud Consent Logs Table
CREATE TABLE IF NOT EXISTS cloud_consent_logs (
  id TEXT PRIMARY KEY NOT NULL,
  timestamp INTEGER NOT NULL,
  destination_provider TEXT NOT NULL,
  query_intent TEXT NOT NULL,
  disclosed_fields_json TEXT NOT NULL,
  payload_sha256 TEXT NOT NULL,
  user_decision TEXT NOT NULL
);

-- 6. OCR Full-Text Search Virtual Table (FTS5)
CREATE VIRTUAL TABLE IF NOT EXISTS ocr_fts USING fts5(
  doc_id,
  page_num,
  raw_text
);

-- 7. Chat Messages Table
CREATE TABLE IF NOT EXISTS chat_messages (
  id TEXT PRIMARY KEY NOT NULL,
  session_id TEXT NOT NULL,
  role TEXT NOT NULL,
  content TEXT NOT NULL,
  engine_type TEXT,
  citations_json TEXT,
  trend_json TEXT,
  created_at INTEGER NOT NULL,
  latency_ms INTEGER,
  is_deflected INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_chat_messages_session ON chat_messages(session_id, created_at ASC);
```

---

## 3. Data Access Objects (DAOs)

The `AppDatabase` class (`lib/core/database/app_database.dart`) provides prepared statements and query methods:

| Method Name | Parameters | Returns | SQL Operation |
|---|---|---|---|
| `insertDocument` | `DocumentEntry doc` | `void` | `INSERT INTO documents (...) VALUES (...)` |
| `updateDocument` | `DocumentEntry doc` | `void` | `UPDATE documents SET ... WHERE id = ?` |
| `getDocumentById` | `String id` | `DocumentEntry?` | `SELECT * FROM documents WHERE id = ?` |
| `getAllDocuments` | `String? filterType, bool abnormalOnly` | `List<DocumentEntry>` | Filtered query joined with observations, sorted by date DESC |
| `searchDocuments` | `String query` | `List<DocumentEntry>` | `LIKE %query%` across titles, providers, test names, and drug names |
| `deleteDocument` | `String id` | `void` | `DELETE FROM documents WHERE id = ?` (triggers foreign key cascades) |
| `insertObservations` | `List<ObservationEntry>` | `void` | Batch transaction insert with prepared statement |
| `updateObservation` | `ObservationEntry obs` | `void` | Updates observation values, verified flag, and confidence |
| `getObservationsForDocument` | `String docId` | `List<ObservationEntry>` | `SELECT * FROM observations WHERE doc_id = ? ORDER BY page_num ASC` |
| `getObservationsByCanonicalCode` | `String canonicalCode` | `List<ObservationEntry>` | `SELECT * FROM observations WHERE canonical_code = ? ORDER BY observed_at ASC` |
| `getAllMedications` | `int? sinceTimestamp` | `List<MedicationEntry>` | `SELECT * FROM medications WHERE prescribed_at >= ?` |
| `insertConsentLog` | `CloudConsentEntry log` | `void` | `INSERT INTO cloud_consent_logs (...) VALUES (...)` |
| `getAllConsentLogs` | None | `List<CloudConsentEntry>` | `SELECT * FROM cloud_consent_logs ORDER BY timestamp DESC` |
| `insertChatMessage` | `ChatMessageEntry msg` | `void` | `INSERT INTO chat_messages (...) VALUES (...)` |
| `getChatMessages` | `String sessionId` | `List<ChatMessageEntry>` | `SELECT * FROM chat_messages WHERE session_id = ? ORDER BY created_at ASC` |
| `clearChatMessages` | `String sessionId` | `void` | `DELETE FROM chat_messages WHERE session_id = ?` |
| `wipeAllData` | None | `void` | Deletes all records from all tables and FTS index |

---

## 4. External Cloud AI Relay API Contract

* **Host Endpoint:** `https://relay.swaiva.internal/v1/reason`
* **Transport:** HTTPS POST via `Dio` (`lib/core/ai/cloud_relay_client.dart`).
* **Max Payload Budget:** **32,768 bytes (32 KB)**. Outbound payloads exceeding this limit fail client-side pre-flight checks.
* **Statelessness Guarantee:** Google Cloud Run Relay does not persist prompts, payloads, or IP addresses to Cloud SQL, Firestore, Cloud Storage, or disk.

### 4.1 Outbound Request Contract (Minified JSON)

```json
{
  "request_id": "1741520000000",
  "intent": "COMPLEX_QA",
  "user_prompt": "Compare my sugar and HbA1c across my last three visits.",
  "demographics": {
    "age_bracket": "40-49",
    "sex": "M"
  },
  "minimized_context": {
    "observations": [
      {
        "code": "HBA1C",
        "value": 6.8,
        "unit": "%",
        "ref": "4.0 - 5.6",
        "date": "2026-01-15"
      },
      {
        "code": "HBA1C",
        "value": 6.2,
        "unit": "%",
        "ref": "4.0 - 5.6",
        "date": "2025-08-10"
      },
      {
        "code": "GLUCOSE_FASTING",
        "value": 110.0,
        "unit": "mg/dL",
        "ref": "70 - 99",
        "date": "2026-01-15"
      }
    ],
    "medications": [
      {
        "generic_name": "Metformin",
        "dosage": "500 mg",
        "frequency": "Twice daily"
      }
    ]
  }
}
```

### 4.2 Inbound Response Contract

```json
{
  "status": "success",
  "model": "gemini-2.5-flash",
  "response": {
    "source_facts": [
      "HbA1c was 6.2% on 10 Aug 2025 and 6.8% on 15 Jan 2026.",
      "Fasting blood glucose was 110 mg/dL on 15 Jan 2026."
    ],
    "deterministic_calculations": {
      "hba1c_delta": "+0.6 %",
      "hba1c_percent_change": "+9.7%"
    },
    "educational_explanation": "Across your last two lab reports, your HbA1c increased by 0.6% (+9.7% relative change), while your fasting glucose remains elevated above the standard reference range.",
    "suggested_questions": [
      "Discuss with your doctor whether target testing intervals or medication titration are indicated."
    ]
  },
  "disclaimer": "This summary organizes facts verbatim from your uploaded records. It is not medical advice.",
  "latency_ms": 820
}
```
