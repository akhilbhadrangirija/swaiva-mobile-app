# Swaiva — Technical Decisions & Architecture Decision Records (ADRs)

**Document ID:** `SWAIVA-DOC-ADR-v1.0`  
**Date:** November 2026  
**Status:** Approved  

---

## ADR-001: Cross-Platform Flutter Implementation of Android Native PRD

### Context
The PRD specifies Kotlin, Jetpack Compose, Room, and Android Keystore. The Master Prompt directs the development of a production-ready Flutter mobile application implementing all PRD invariants and specifications.

### Decision
Implement Swaiva using Flutter 3.47+ / Dart 3.13+ targeting Android SDK 29–35. Cross-platform capabilities will be leveraged for UI, business logic, deterministic math, and routing, while native Android Keystore, SQLCipher, and ML Kit capabilities are bound via tested plugins and dedicated Platform Channels.

### Consequences
- **Positive:** Single, expressive codebase for UI, presentation, state management, and business logic. Easy future extensibility to iOS/Desktop while maintaining full Android hardware security compliance.
- **Mitigation:** Custom Kotlin MethodChannels will be used where Flutter plugins lack exact APIs (e.g. Android AICore GenAI Prompt API).

---

## ADR-002: State Management via Riverpod 2.x

### Context
Complex state interactions across background ingestion, asynchronous OCR parsing, interactive chart timelines, and privacy modal approvals require a robust, testable state management system.

### Decision
Adopt `flutter_riverpod` (v2.x) with code generation (`riverpod_generator`, `riverpod_annotation`).

### Consequences
- **Positive:** Compile-time safe providers, automatic caching and disposal, clean separation of UI from logic, and effortless mocking in test suites via `ProviderScope(overrides: [...])`.
- **Alternatives Considered:** BLoC (more boilerplate for simple state), Provider (lacks modern asynchronous safety and test overrides).

---

## ADR-003: Relational Persistence with Drift + SQLCipher

### Context
The PRD requires encrypted SQLite storage matching strict SQL schemas (`documents`, `observations`, `medications`, `clinical_events`, `cloud_consent_logs`) with foreign key constraints, cascading deletes, and complex compound indices.

### Decision
Use **Drift** (`drift`, `drift_dev`) backed by **SQLCipher** (`sqlite3_flutter_libs` with SQLCipher).

### Consequences
- **Positive:** Type-safe Dart queries, reactive stream queries (`watch()`), automated schema migration verification, and 256-bit AES database encryption at rest.
- **Alternatives Considered:** Hive / Isar (No SQLCipher relational cascade support, not suited for complex relational joins and LOINC queries).

---

## ADR-004: Encryption & Key Management via Android Keystore

### Context
PRD Section 1 & Section 2 require non-negotiable AES-256-GCM encryption for stored PDF/image files and SQLCipher database keys without hardcoding secrets.

### Decision
Derive master encryption keys from the Android Keystore using `flutter_secure_storage` (backed by Android Keystore / EncryptedSharedPreferences) alongside custom AES-GCM Dart cryptographic ciphers (`cryptography` or `pointycastle`).

### Consequences
- **Positive:** Hardware-backed key protection (StrongBox/TEE), zero plaintext keys in memory dumps or app preferences.

---

## ADR-005: Visual Charts & Longitudinal Comparison via `fl_chart`

### Context
FEAT-04 requires interactive longitudinal line/scatter charts plotting biomarker values over time with shaded reference range bands (`ref_range_low` to `ref_range_high`) and tappable points linking to document provenance.

### Decision
Use `fl_chart` configured with custom `LineChartData`, `ExtraLinesData` (for reference range horizontal bands), and touch callbacks (`LineTouchData`) to trigger document citations.

### Consequences
- **Positive:** High-performance hardware-accelerated Flutter rendering, highly customizable tooltips, and interactive point selection.

---

## ADR-006: Deterministic Offline Appointment Brief PDF Generation

### Context
FEAT-06 requires exporting an offline, publication-quality A4 clinical summary and question brief without requiring cloud rendering or web views.

### Decision
Use the pure Dart `pdf` and `printing` packages to generate vector A4 documents matching clinical document layouts, complete with tabular biomarkers, trend sparklines, and provenance citations.

### Consequences
- **Positive:** Zero network egress, deterministic pixel-perfect output, and native Android print/share integration.

---

## ADR-007: Non-SaMD Clinical Safety Guardrail Engine

### Context
In-scope invariant #2 strictly mandates that Swaiva organize, compare, and explain records without diagnosing conditions or prescribing medications.

### Decision
Implement a multi-tier deterministic safety guardrail filter (`SafetyGuardrailFilter`) executed on both local and cloud AI outputs. It scans responses with regex patterns for diagnostic assertions (`"you have diabetes"`, `"diagnosed with"`) and prescriptive commands (`"take 500mg"`, `"stop taking"`, `"dosage"`), immediately rejecting or sanitizing the output and enforcing standard educational disclaimers.

### Consequences
- **Positive:** Zero reliance on LLM self-policing; deterministic clinical compliance.

---

## ADR-008: Multi-Pattern Local PII Scrubber

### Context
FEAT-07 and Invariant #1 mandate that no direct or indirect PII ever leave the device when the user opts in to cloud AI escalation.

### Decision
Implement a zero-dependency Dart regex sanitization pipeline (`PiiScrubber`) designed specifically for Indian medical reports, stripping 10-digit phone numbers (+91), Aadhaar numbers, UHID/MRN patient tokens, emails, addresses, and physician names, accompanied by an exhaustive unit test suite.

### Consequences
- **Positive:** Zero data egress leakage, transparent display of redacted fields in the disclosure modal.
