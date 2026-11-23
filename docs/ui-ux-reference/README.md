# Swaiva UI/UX Reverse-Engineering Documentation

## Executive Overview

**Swaiva** is a **Local-First, Zero-Trust, Source-Cited Personal Health Memory** mobile application built with Flutter (Dart 3.x) targeting Android (Min SDK 21 / Min SDK 29 for advanced ML features, Target SDK 35). Its core value proposition is transforming fragmented clinical health records (PDFs, lab reports, prescriptions, scans) into a continuous, interactive longitudinal health story stored exclusively in an on-device encrypted vault.

This documentation repository is a comprehensive, technical reverse-engineering reference of the entire existing Swaiva application implementation. It details 100% of the UI screens, design tokens, visual hierarchy, user interactions, micro-animations, component specifications, state management, background extraction logic, and local database schemas.

The primary objective of this documentation package is to serve as the **authoritative blueprint** for any senior frontend engineer, product team, or AI coding agent tasked with completely rebuilding or redesigning the application's user interface while preserving **100% functional parity and clinical safety guardrails**.

---

## Application Summary & Value Proposition

| Dimension | Specification |
|---|---|
| **App Name** | Swaiva |
| **Tagline** | Source-Cited Personal Health Memory |
| **Current Target Platform** | Android (Flutter 3.x, Dart 3.13.2+) |
| **Architecture Paradigm** | Local-First, Zero-Persistence Cloud Relay, Zero Unauthorized Egress |
| **Storage & Security** | SQLite / SQLCipher (`AppDatabase`), AES-256-GCM File Vault (`EncryptedVault`), Android Keystore (`KeystoreProvider`), Biometric Session Guard (`BiometricService`) |
| **On-Device Vision & OCR** | Google ML Kit Document Scanner, Google ML Kit Text Recognition v2, `Printing.raster` PDF page rasterizer |
| **On-Device Clinical Normalization** | 100+ Indian biomarker dictionary (`biomarker_dictionary.json`), LOINC-like codes, regex OCR token cross-verifier |
| **AI Inference Engines** | 1. Zero-byte deterministic local tool dispatcher (`QaToolDispatcher`)<br>2. On-device LiteRT LLM (`LocalAiModelManager`, Gemma 2B/4B)<br>3. Google Built-in AICore / Gemini Nano<br>4. Opt-in stateless Google Cloud Run Relay (Gemini 2.5 Flash) gated behind blocking Privacy Firewall |
| **Clinical Safety Boundary** | Strict Non-SaMD (Software as a Medical Device) educational framing; zero diagnostic claims or medication adjustments; non-negotiable medical disclaimers |

---

## Documentation Navigation Guide

This reference suite is modularized into 11 dedicated architectural documents:

```
docs/ui-ux-reference/
├── README.md                                 # Executive summary, reading roadmap, and runtime status
├── 01-app-architecture.md                   # Repository topology, state management, routing, & modules
├── 02-screen-inventory.md                    # Complete registry of all 10 screens & 7 modals/dialogs
├── 03-screen-specifications.md               # Pixel-level layout hierarchy, component trees, & screen states
├── 04-component-inventory.md                 # Reusable atomic, molecular, and domain UI widgets
├── 05-interaction-and-user-flows.md          # 9 End-to-end user journeys with Mermaid flowcharts
├── 06-functional-specifications.md           # Business rules, OCR ingestion, clinical math, & guardrails
├── 07-design-system.md                       # Cosmic Slate design tokens (colors, typography, radii, glass)
├── 08-api-and-data-mapping.md                # SQLite schemas, DAOs, PII scrubbing, & Cloud Relay contracts
├── 09-redesign-implementation-checklist.md   # Step-by-step UI redesign checklist and parity verification
└── 10-coverage-and-gaps.md                   # Inspection audit, verified facts vs. assumptions, and gaps
```

### Reading Paths by Role

1. **UI/UX Designer / Product Designer:**
   - Start with [07-design-system.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/07-design-system.md) for design tokens, typography, and card treatments.
   - Read [02-screen-inventory.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/02-screen-inventory.md) and [03-screen-specifications.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/03-screen-specifications.md) for screen hierarchies.
   - Review [05-interaction-and-user-flows.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/05-interaction-and-user-flows.md) for user journeys and transitions.

2. **Frontend Engineer Rebuilding UI:**
   - Read [01-app-architecture.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/01-app-architecture.md) for router configuration and state providers.
   - Study [04-component-inventory.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/04-component-inventory.md) for widget interfaces, variants, and props.
   - Follow [09-redesign-implementation-checklist.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/09-redesign-implementation-checklist.md) as the execution tracking matrix.

3. **Backend / AI / Systems Engineer:**
   - Inspect [06-functional-specifications.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/06-functional-specifications.md) for OCR and deterministic math engines.
   - Read [08-api-and-data-mapping.md](file:///Users/akhilbg/Code/swaiva-app/docs/ui-ux-reference/08-api-and-data-mapping.md) for database tables, SQL queries, and Cloud Relay contracts.

---

## Runtime Verification & Screenshot Limitation Notice

> [!IMPORTANT]
> **Runtime Environment Disclosure:**
> As verified in the execution shell (`flutter devices` and `adb devices`), there are currently no connected Android Virtual Devices (AVDs) or physical mobile hardware instances attached in this execution environment. Furthermore, because Swaiva relies fundamentally on Android native platform plugins (`google_mlkit_text_recognition`, `google_mlkit_document_scanner`, `local_auth`, `flutter_edge_ai`), running on host macOS desktop or headless web is not supported.
>
> In accordance with strict reverse-engineering protocols, **no screenshots have been fabricated**. Every component structure, interaction handler, pixel metric, and state permutation documented herein has been extracted via direct static semantic analysis of the Flutter source code (`lib/`), unit/widget test suites (`test/`), the official product requirements document (`swaiva_phase_1_prd_agentic_source_of_truth.md`), and the 4,004-line standalone reference prototype (`swaiva-mobile.html`).

---

## Core Invariants for UI Redesign

Any redesign of Swaiva **must** preserve these 4 non-negotiable invariants:

1. **Zero Unauthorized Network Egress:** The client must work 100% offline. No background telemetry or analytics. Network access to Cloud Relay is only permissible when the user explicitly approves the modal in the Privacy Firewall.
2. **Clinical Safety Boundary (Non-SaMD):** Never synthesize diagnostic advice, prescriptions, or clinical risk scores. All AI outputs must append educational disclaimers.
3. **Mandatory Provenance & Fact Separation:** Every clinical claim must link to a document ID, page number, and bounding box. The UI must clearly distinguish between verbatim raw facts, deterministic calculations, and educational text.
4. **Local Hardware Biometrics:** Vault data must remain shielded behind hardware biometric authentication (Fingerprint / Face ID / PIN) on cold start and after 60 seconds of background inactivity.
