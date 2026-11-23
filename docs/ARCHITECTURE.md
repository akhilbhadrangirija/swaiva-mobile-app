# Swaiva — Flutter Technical Architecture Specification

**Document ID:** `SWAIVA-DOC-ARCH-v1.0`  
**Date:** November 2026  
**Status:** Approved for Architecture & Planning  

---

## 1. Architectural Philosophy & Principles

Swaiva is built around four foundational architectural pillars:
1. **Local-First & Offline Resilience:** All core capabilities (encryption, ingestion, OCR, normalization, timeline, longitudinal analytics, local search, and PDF generation) execute with zero active network connections.
2. **Feature-First Clean Architecture:** Strict separation of Presentation, Domain, Data, and Core infrastructure layers within self-contained feature boundaries.
3. **Provable Clinical Provenance:** Clinical facts are never free-floating strings; every record is tied to its originating document, page index, and normalized bounding box coordinates.
4. **Deterministic Gateways over LLMs:** Generative AI is strictly employed for classification and textual translation into structured schemas. All mathematics, comparisons, and safety filtering are strictly deterministic.

---

## 2. Layered System Architecture

```text
┌────────────────────────────────────────────────────────────────────────┐
│                        PRESENTATION LAYER (UI)                         │
│  ┌──────────────────────┬──────────────────────┬────────────────────┐  │
│  │     Timeline UI      │      Trends UI       │    Ask & Prep UI   │  │
│  │ (Reverse-Chron Feed) │ (Biomarker Charts)   │ (Cited Search/QA)  │  │
│  └──────────┬───────────┴──────────┬───────────┴──────────┬─────────┘  │
│             │                      │                      │            │
│  ┌──────────▼──────────────────────▼──────────────────────▼─────────┐  │
│  │       Provenance Viewer Modal & Privacy Firewall Sheet           │  │
│  └─────────────────────────────────┬────────────────────────────────┘  │
└────────────────────────────────────┼───────────────────────────────────┘
                                     │ State Management (Riverpod)
┌────────────────────────────────────▼───────────────────────────────────┐
│                          DOMAIN LAYER                                  │
│  ┌──────────────────────────────────────────────────────────────────┐  │
│  │ Use Cases: IngestDocument, ExtractBiomarkers, NormalizeResults,  │  │
│  │            ComputeTrends, ExecuteCitedQA, BuildVisitBrief,       │  │
│  │            SanitizePiiContext, DispatchCloudRelayReason          │  │
│  └─────────────────────────────────┬────────────────────────────────┘  │
│  ┌─────────────────────────────────▼────────────────────────────────┐  │
│  │ Entities & Value Objects: Document, Observation, Medication,     │  │
│  │                           ClinicalEvent, BoundingBox, Citation   │  │
│  └─────────────────────────────────┬────────────────────────────────┘  │
└────────────────────────────────────┼───────────────────────────────────┘
                                     │ Repository Contracts
┌────────────────────────────────────▼───────────────────────────────────┐
│                           DATA LAYER                                   │
│  ┌─────────────────────────┬─────────────────────────┬──────────────┐  │
│  │ DocumentVaultRepository │ ObservationRepository   │ ConsentRepo  │  │
│  └──────────┬──────────────┴──────────┬──────────────┴───────┬──────┘  │
│             │                         │                      │         │
│  ┌──────────▼──────────────┐ ┌────────▼─────────────┐ ┌──────▼──────┐  │
│  │  AES-256 Encrypted File │ │ Drift + SQLCipher DB │ │ Vector Index│  │
│  │  Vault (App Private)    │ │ (Relational Storage) │ │ (Cos Sim)   │  │
│  └─────────────────────────┘ └──────────────────────┘ └─────────────┘  │
└────────────────────────────────────┬───────────────────────────────────┘
                                     │ Infrastructure Services
┌────────────────────────────────────▼───────────────────────────────────┐
│                      CORE SERVICES & PLATFORM                          │
│  ┌───────────────────┬───────────────────┬──────────────────────────┐  │
│  │ ML Kit OCR Engine │ Local AI Engine   │ Deterministic Normalizer │  │
│  │ & PDF Renderer    │ (AICore / Gemma)  │ (Biomarker Dict + Regex) │  │
│  ├───────────────────┼───────────────────┼──────────────────────────┤  │
│  │ Biometric Auth    │ PII Scrubber &    │ Stateless Cloud Run      │  │
│  │ (Android Keystore)│ Privacy Firewall  │ Client (Opt-in Only)     │  │
│  └───────────────────┴───────────────────┴──────────────────────────┘  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Directory & Package Structure

```text
lib/
├── app/
│   ├── app.dart                        # MaterialApp.router bootstrap
│   ├── config/                         # Environment & build constants
│   ├── lifecycle/                      # App lifecycle & 60s biometric lock
│   ├── router/                         # Declarative go_router routes & shells
│   └── theme/                          # Material 3 typography, color tokens, palettes
│
├── core/
│   ├── ai/                             # Local & Cloud AI engine abstractions
│   │   ├── cloud_relay_client.dart     # Cloud Run POST /v1/reason client
│   │   ├── local_ai_engine.dart        # AICore / Gemma interface
│   │   ├── local_vector_index.dart     # Cosine similarity vector search
│   │   └── safety_guardrail.dart       # Deterministic clinical safety filter
│   ├── constants/                      # App-wide constants & enums
│   ├── database/                       # Drift + SQLCipher implementation
│   │   ├── connection/                 # Encrypted SQLite connection factory
│   │   ├── daos/                       # DocumentDao, ObservationDao, ConsentDao
│   │   ├── tables/                     # Documents, Observations, Meds, Events
│   │   └── app_database.dart           # Database schema & migrations
│   ├── errors/                         # Domain failures & exception mappers
│   ├── normalizer/                     # Deterministic clinical normalizer
│   │   ├── biomarker_dictionary.dart   # Top 200 Indian lab tests & synonyms
│   │   └── units_and_ranges.dart       # Unit standardizer & range parser
│   ├── ocr/                            # OCR & PDF rendering pipeline
│   │   ├── mlkit_ocr_service.dart      # Text recognition & bounding boxes
│   │   └── pdf_render_service.dart     # High-DPI page bitmap renderer
│   ├── security/                       # Security & cryptographic services
│   │   ├── biometric_service.dart      # Hardware biometric authentication
│   │   ├── encrypted_vault.dart        # AES-256-GCM file encryption service
│   │   ├── keystore_provider.dart      # Android Keystore master key manager
│   │   └── pii_scrubber.dart           # Multi-pattern regex PII sanitizer
│   └── utils/                          # Date formats, logging, math helpers
│
├── features/
│   ├── appointment_prep/               # FEAT-06: Doctor visit brief & PDF export
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── extraction/                     # FEAT-02: Structured extraction & review
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── privacy_firewall/               # FEAT-07: Consent modal & audit ledger
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── provenance_viewer/              # Document viewer with bbox highlights
│   │   └── presentation/
│   ├── qa/                             # FEAT-05: Cited Q&A and hybrid search
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── timeline/                       # FEAT-03: Reverse-chronological feed
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── trends/                         # FEAT-04: Longitudinal charts & deltas
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   └── vault/                          # FEAT-01: Ingestion, export & wipe
│       ├── data/
│       ├── domain/
│       └── presentation/
│
└── shared/                             # Reusable design components
    ├── widgets/                        # CitationChip, StatusBadge, GlassCard
    └── extensions/                     # DateTime, String, Context extensions
```

---

## 4. State Management Strategy

- **Solution:** `flutter_riverpod` (v2.x with code generation / `@riverpod`).
- **Rationale:**
  - Compile-time safety and declarative dependency injection without global singletons.
  - Granular reactivity avoiding unnecessary widget rebuilds in data-heavy screens.
  - Native support for asynchronous data streams (`AsyncValue`, `StreamProvider`, `FutureProvider`).
  - Seamless testability via provider overrides in unit and widget test harnesses.

---

## 5. Security & Cryptographic Architecture

1. **Master Key Management:**
   - Generated via Android Keystore (`AndroidKeyStore`) with StrongBox backed hardware security when available.
   - Master key is never stored in plaintext on disk or exported outside secure hardware.
2. **Encrypted File Vault (AES-256-GCM):**
   - Incoming files (PDFs, images) are encrypted with AES-256 in Galois/Counter Mode (GCM) with an initialization vector (IV) unique to each file before being written to app-private storage.
   - Decrypted files are read as memory streams for rendering; temporary unencrypted disk copies are strictly prohibited.
3. **Database Encryption (SQLCipher):**
   - SQLite relational database encrypted end-to-end via 256-bit AES cipher (`sqlite3_flutter_libs` with SQLCipher).
   - Key is derived securely from the Android Keystore on application unlock.
4. **Biometric Session Guard:**
   - Cold launch requires biometric or device credential authentication.
   - App lifecycle observer tracks background duration; transitioning from background to foreground after $> 60$ seconds locks the UI and requires re-authentication.
5. **PII Scrubbing Pipeline:**
   - Multi-layer regex sanitizer strips:
     - Indian mobile numbers (`^(?:\+91|91|0)?[6-9]\d{9}$`).
     - Aadhaar numbers (`\b\d{4}[ -]?\d{4}[ -]?\d{4}\b`).
     - Hospital UHID/MRN barcodes and numeric identifiers.
     - Email addresses and patient personal names.
   - Zero outbound transmission without explicit user consent on the verified preview JSON.
