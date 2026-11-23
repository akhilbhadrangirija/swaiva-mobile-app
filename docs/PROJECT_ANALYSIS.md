# Swaiva — Project Analysis & Reconnaissance

**Document ID:** `SWAIVA-DOC-ANALYSIS-v1.0`  
**Date:** November 2026  
**Status:** Approved for Architecture & Planning  

---

## 1. Executive Summary

Swaiva is a **local-first, zero-trust cloud, source-cited personal health memory application** designed to ingest, parse, normalize, and visualize medical documents (Indian lab reports, prescriptions, discharge summaries) completely offline, with strict clinical safety guardrails (Non-SaMD boundary) and an opt-in privacy firewall for cloud AI escalation.

This analysis evaluates the current state of the repository, the runtime environment, the technical requirements in `swaiva_phase_1_prd_agentic_source_of_truth.md`, and the architectural approach required to deliver a production-grade Flutter application.

---

## 2. Environment & Toolchain Inspection

A comprehensive inspection of the host system and environment reveals:

| Component | Version / Specification | Status |
| :--- | :--- | :--- |
| **Operating System** | macOS 26.6.2 (Darwin arm64 - Apple Silicon) | Supported |
| **Flutter SDK** | **Flutter 3.47.2** (Channel stable) | Verified & Active |
| **Dart SDK** | **Dart 3.13.2** | Verified & Active |
| **Android Toolchain** | Android SDK 36.0.0, Platform Tools, OpenJDK 17 (`/opt/homebrew/opt/openjdk@17`) | Verified & Ready |
| **Connected Devices** | 2 physical/virtual devices detected by `flutter doctor` | Ready for testing |
| **Git Status** | Branch `main`, Clean working tree, initial commit `bd2fdbb` ("Created PRD") | Clean |

---

## 3. Existing Codebase Analysis

- **Repository Root:** `/Users/akhilbg/Code/swaiva-app`
- **Existing Content:**
  - `swaiva_phase_1_prd_agentic_source_of_truth.md` (351 lines, complete PRD)
  - `.git/` (git version control initialized)
- **Scaffolding Status:** The project is in a clean greenfield state. No premature code, conflicting dependencies, or partial implementations exist. This allows establishing an architectural foundation following Clean Architecture, feature-first modularity, strict null safety, and full testability without technical debt.

---

## 4. PRD vs. Platform Cross-Analysis

The PRD (`swaiva_phase_1_prd_agentic_source_of_truth.md`) specifies requirements referencing Android native technologies (Kotlin, Jetpack Compose, Room, Android Keystore, ML Kit, AICore). The Master Instruction directs the implementation of this PRD as a **production-ready Flutter application**.

Below is the verified mapping between native Android capabilities specified in the PRD and their production-ready Flutter equivalents:

| PRD Native Android Reference | Production Flutter Implementation | Technical Strategy & Compatibility |
| :--- | :--- | :--- |
| **UI & Layout**<br>`Jetpack Compose (Material 3)` | **Flutter Material 3** (`ThemeData(useMaterial3: true)`) | Native 60/120fps UI, responsive layout, custom Canvas rendering for trend charts and sparklines. |
| **Database**<br>`Room + SQLCipher (net.zetetic)` | **Drift** (`drift` + `sqlite3_flutter_libs`) with **SQLCipher** FFI encryption | Robust compile-time type-safe relational database with full SQLCipher AES-256 database encryption. |
| **Master Key & Keystore**<br>`androidx.security:security-crypto` | **`flutter_secure_storage`** / **Android Keystore Platform Channel** | Cryptographic master key generated and stored inside the Android hardware-backed Keystore / StrongBox. |
| **Document Scanning**<br>`ML Kit Document Scanner` | **`google_mlkit_document_scanner`** / Android Intent | Multi-page camera scanning with automated edge detection, perspective rectification, and shadow removal. |
| **OCR Pipeline**<br>`ML Kit Text Recognition v2` | **`google_mlkit_text_recognition`** | On-device text recognition with character, line, and block coordinates normalized to `[0.0, 1.0]`. |
| **PDF Rendering**<br>`android.graphics.pdf.PdfRenderer` | **`pdfx`** / **`native_pdf_renderer`** | Off-thread background rendering of PDF pages to high-DPI bitmaps (200-300 DPI) for OCR and preview. |
| **Biometrics**<br>`androidx.biometric:biometric` | **`local_auth`** | Hardware biometric authentication (Fingerprint, Face Unlock, Device Credential) on cold launch and app resume (>60s). |
| **App Sharing**<br>`ACTION_SEND / ACTION_SEND_MULTIPLE` | **`receive_sharing_intent`** + AndroidManifest filters | Ingest PDFs and images shared directly from WhatsApp, Gmail, or Android Files app into the vault. |
| **On-Device LLM**<br>`Gemini Nano (AICore) / Gemma (MediaPipe)` | **Platform Channel Bridge** to AICore / MediaPipe GenAI Tasks | Clean abstraction layer (`OnDeviceAiEngine`) querying Gemini Nano via Android AICore with fallback to local Gemma or deterministic rule engine. |
| **Cloud Relay Client**<br>`Stateless Cloud Run -> Gemini Flash` | **`dio`** with zero-logging interceptor | Strict HTTP client routing sanitized payloads to Cloud Run `POST /v1/reason` only after explicit user consent. |
| **PDF Brief Export**<br>`PrintedPdfDocument` | **`pdf`** + **`printing`** packages | 100% offline A4 clinical visit brief generation and system print/share sheet. |

---

## 5. Architectural Invariants Validation

All architectural plans and module designs strictly enforce the four non-negotiable PRD invariants:
1. **Zero Unauthorized Network Egress:** Offline-first architecture. All parsing, OCR, indexing, and timeline viewing operate with airplane mode active. Network dependencies are isolated to a single consent-gated service.
2. **Strict Clinical Safety Boundary (Non-SaMD):** Purely observational framing; automatic deterministic post-processor rejects diagnostic or prescriptive phrases.
3. **Mandatory Provenance & Fact Separation:** Every extracted entity stores document ID, page number, and bounding box coordinates. UI separates source facts from educational context.
4. **Zero-Persistence Cloud Relay:** Stateless relay architecture discarding memory and telemetry containing PHI.
