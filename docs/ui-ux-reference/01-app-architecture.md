# 01. Application Architecture

## 1. Repository Topology

The Swaiva application is organized as a clean, feature-modularized Flutter codebase utilizing **Riverpod** for dependency injection and state management, **GoRouter** for declarative navigation, and an isolated **Core** layer for security, local database persistence, AI engines, and clinical normalizers.

```
/Users/akhilbg/Code/swaiva-app/
├── android/                             # Native Android project (Min SDK 21, Target SDK 35)
├── assets/
│   ├── data/
│   │   └── biomarker_dictionary.json   # 100+ biomarker dictionary with LOINC codes & aliases
│   └── icon/                            # Adaptive app icons (foreground, monochrome, background)
├── docs/                                # Technical specifications & architecture PRD
├── lib/
│   ├── app/                             # Application root, theme, router, and constants
│   │   ├── config/
│   │   │   └── app_constants.dart       # App constants, disclaimers, timeouts, and DB name
│   │   ├── router/
│   │   │   ├── app_router.dart          # GoRouter configuration with StatefulShellRoute
│   │   │   └── app_shell.dart           # Root scaffold, top header, greeting bar, floating nav, FAB
│   │   ├── theme/
│   │   │   ├── app_colors.dart          # Cosmic Slate color palette tokens & backward-compat aliases
│   │   │   ├── app_theme.dart           # ThemeData definition matching dark design system
│   │   │   └── app_typography.dart      # Typography hierarchy (Manrope sans + DM Mono)
│   │   └── app.dart                     # SwaivaApp widget with AppLockGuard wrapping
│   ├── core/                            # Zero-trust security, DB, AI, and normalizer core
│   │   ├── ai/                          # AI engines, prompts, model manager, & cloud client
│   │   │   ├── ai_engine_types.dart     # Supported inference engine enum & metadata
│   │   │   ├── cloud_relay_client.dart  # Stateless Dio client for Google Cloud Run Relay
│   │   │   ├── local_ai_model_manager.dart # Gemma LiteRT model downloader & lifecycle manager
│   │   │   ├── local_document_extractor.dart # ML Kit OCR & clinical fact extractor
│   │   │   ├── local_llm_service.dart   # On-device prompt execution interface
│   │   │   ├── safety_guardrail.dart    # Non-SaMD safety filters & emergency triage detection
│   │   │   ├── structured_extraction_service.dart # JSON structured output extractor
│   │   │   └── swaiva_system_prompt.dart # System prompt enforcing citation formatting
│   │   ├── database/                    # SQLite relational persistence via sqlite3
│   │   │   ├── models/                  # Data entry models with fromMap/toMap & copyWith
│   │   │   │   ├── chat_message_entry.dart
│   │   │   │   ├── clinical_event_entry.dart
│   │   │   │   ├── cloud_consent_entry.dart
│   │   │   │   ├── document_entry.dart
│   │   │   │   ├── medication_entry.dart
│   │   │   │   └── observation_entry.dart
│   │   │   └── app_database.dart        # SQLite schema initialization, indices, & DAOs
│   │   ├── normalizer/                  # Clinical entity parsing & OCR verification
│   │   │   ├── biomarker_dictionary.dart # Canonical code matcher & synonym resolver
│   │   │   └── ocr_token_verifier.dart  # Numeric bounding box cross-verification
│   │   └── security/                    # Hardware biometric & vault encryption
│   │       ├── app_lock_provider.dart   # Riverpod notifier managing locked/unlocked state
│   │       ├── biometric_service.dart   # LocalAuthentication & auto-lock lifecycle timer
│   │       ├── encrypted_vault.dart     # AES-256-GCM file encryption & wiping
│   │       ├── keystore_provider.dart   # Secure key generation via flutter_secure_storage
│   │       └── pii_scrubber.dart        # Indian medical PII redactor & payload sanitizer
│   ├── features/                        # Domain feature modules
│   │   ├── appointment_prep/            # Doctor visit brief & PDF generation
│   │   │   └── domain/
│   │   │       └── visit_brief_service.dart # Visit brief aggregation & PDF builder
│   │   ├── extraction/                  # Human-in-the-loop review
│   │   │   └── presentation/
│   │   │       └── review_screen.dart   # Manual fact verification & editing screen
│   │   ├── home/                        # Overview dashboard
│   │   │   └── presentation/
│   │   │       └── home_screen.dart     # Hero card, import trigger, ask teaser, story, timeline
│   │   ├── privacy_firewall/            # Vault center, audit history, & disclosure modal
│   │   │   └── presentation/
│   │   │       ├── audit_history_screen.dart # Log of all approved/cancelled cloud requests
│   │   │       ├── lock_screen.dart     # Fullscreen biometric lock overlay
│   │   │       ├── privacy_vault_center_screen.dart # "You" tab, privacy core, wipe, export
│   │   │       └── widgets/
│   │   │           ├── app_lock_guard.dart # Top-level lifecycle observer & lock barrier
│   │   │           └── disclosure_modal.dart # Blocking pre-egress firewall consent sheet
│   │   ├── provenance_viewer/           # Interactive document canvas & bounding box inspector
│   │   │   └── presentation/
│   │   │       └── provenance_viewer_screen.dart # Document canvas, page switcher, zoom, bbox
│   │   ├── qa/                          # Conversational cited health memory & prep
│   │   │   ├── domain/
│   │   │   │   ├── models/
│   │   │   │   │   └── structured_health_response.dart # Structured response model
│   │   │   │   ├── grounded_qa_service.dart # Hybrid RAG service combining tools & LLMs
│   │   │   │   └── qa_tool_dispatcher.dart # Deterministic Layer A tool execution
│   │   │   └── presentation/
│   │   │       ├── ask_prep_screen.dart # Chat screen & doctor visit prep screen
│   │   │       ├── chat_providers.dart  # Riverpod StateNotifier for chat messages
│   │   │       └── widgets/             # Specialized chat response widgets
│   │   │           ├── calculation_details_card.dart
│   │   │           ├── formatted_chat_response.dart
│   │   │           ├── health_chat_message.dart
│   │   │           ├── lab_trend_section.dart
│   │   │           ├── medical_disclaimer_card.dart
│   │   │           ├── model_attribution_badge.dart
│   │   │           ├── source_citation_section.dart
│   │   │           └── trend_insight_card.dart
│   │   ├── timeline/                    # Document feed & timeline
│   │   │   └── presentation/
│   │   │       ├── timeline_screen.dart # Connected history, month groups, search, filters
│   │   │       └── widgets/
│   │   │           └── timeline_document_card.dart # Record card with glowing connector
│   │   ├── trends/                      # Longitudinal comparison
│   │   │   ├── domain/
│   │   │   │   └── trend_calculator.dart # Deterministic biomarker deltas & % change
│   │   │   └── presentation/
│   │   │       ├── trends_screen.dart   # Longitudinal biomarker trends screen
│   │   │       └── widgets/
│   │   │           └── biomarker_trend_chart.dart # Expandable trend card with fl_chart
│   │   └── vault/                       # Document ingestion & repository
│   │       ├── data/
│   │       │   └── document_vault_repository.dart # Ingestion, export, delete, wipe, seed
│   │       └── presentation/
│   │           ├── document_ingestion_service.dart # ML Kit scanner, FilePicker, modal sheet
│   │           └── vault_providers.dart # Riverpod document list & repository providers
│   ├── shared/                          # Reusable UI widgets
│   │   └── widgets/
│   │       ├── dashed_rrect_painter.dart # Custom painter for dashed import borders
│   │       ├── paper_card.dart          # Light high-contrast container (.paper)
│   │       ├── sparkline_chart.dart     # SVG smooth-curve canvas sparkline
│   │       ├── swaiva_badge.dart        # Clinical status badges (high, low, review, ok)
│   │       ├── swaiva_icon_button.dart  # Circular glass action button
│   │       └── swaiva_logo.dart         # Atomic orbital vector logo painter
│   └── main.dart                        # Entry point: DB open, ProviderScope, runApp
└── swaiva-mobile.html                   # 4,004-line standalone HTML prototype reference
```

---

## 2. Navigation Architecture

Swaiva implements declarative routing using `go_router` (v14.8.1). The navigation hierarchy is split into two primary layers:

1. **Stateful Indexed Stack Shell (`AppShell`):** Holds the 5 bottom navigation destinations in memory without resetting tab state.
2. **Root Modal / Fullscreen Navigation:** Holds deep overlays, review screens, provenance viewers, and audit logs over the root navigator.

### Route Map & Hierarchy

```mermaid
flowchart TD
    Root[Root Navigator Key] --> LockGuard[AppLockGuard Overlay: SCR-00 LockScreen]
    LockGuard --> Shell[StatefulShellRoute: AppShell]

    subgraph ShellBranches [Shell Branches / Persistent Tabs]
        Shell --> B0["Branch 0: /home (SCR-01 HomeScreen)"]
        Shell --> B1["Branch 1: /timeline (SCR-02 TimelineScreen) [Initial]"]
        Shell --> B2["Branch 2: /trends (SCR-03 TrendsScreen)"]
        Shell --> B3["Branch 3: /ask-prep (SCR-04 AskPrepScreen)"]
        Shell --> B4["Branch 4: /you (SCR-06 PrivacyVaultCenterScreen)"]
    end

    subgraph RootRoutes [Root Modal / Fullscreen Routes]
        Root --> R1["/privacy-vault (SCR-06 PrivacyVaultCenterScreen)"]
        Root --> R2["/audit-history (SCR-07 AuditHistoryScreen)"]
        Root --> R3["/provenance-viewer (SCR-08 ProvenanceViewerScreen)"]
        Root --> R4["/review-screen (SCR-09 ReviewScreen)"]
    end

    subgraph ModalSheets [Contextual Bottom Sheets & Dialogs]
        B0 -.-> MS1[MOD-01 Add Record Bottom Sheet]
        B1 -.-> MS1
        B1 -.-> MS3[MOD-03 Confirm Delete Document Sheet]
        B1 -.-> R4
        B1 -.-> R3
        B2 -.-> R3
        B3 -.-> MS2[MOD-02 Privacy Firewall Disclosure Modal]
        B3 -.-> MS5[MOD-05 AI Model Selector Sheet]
        B3 -.-> MS6[MOD-06 Custom Model URL Dialog]
        B4 -.-> MS4[MOD-04 Wipe Vault Confirmation Sheet]
        B4 -.-> R2
    end
```

### Route Table

| Route Path | Destination Widget | Navigator | Shell Visibility | Description |
|---|---|---|---|---|
| `/timeline` | `TimelineScreen` | Shell (Branch 1) | Full Shell (Header + Nav + FAB) | Initial landing route. Feed of all imported records grouped by month. |
| `/home` | `HomeScreen` | Shell (Branch 0) | Full Shell (Header + Nav + FAB) | Overview dashboard with Hero orbit graphic, quick actions, featured trend, & recent timeline. |
| `/trends` | `TrendsScreen` | Shell (Branch 2) | Shell (Header + Nav; No FAB) | Longitudinal biomarker trend comparisons and analytics. |
| `/ask-prep` | `AskPrepScreen` | Shell (Branch 3) | Subview (Shell Header & Bottom Nav Hidden) | Cited conversational health Q&A and Doctor Visit Prep mode. |
| `/you` | `PrivacyVaultCenterScreen` | Shell (Branch 4) | Full Shell (Header + Nav; No FAB) | Privacy & Vault Center, security toggles, offline model management, wipe & export. |
| `/privacy-vault` | `PrivacyVaultCenterScreen` | Root | Standalone Screen | Direct destination from Top App Bar shield button. |
| `/audit-history` | `AuditHistoryScreen` | Root | Standalone Screen | Immutable local ledger of all Cloud AI disclosure decisions. |
| `/provenance-viewer` | `ProvenanceViewerScreen` | Root | Standalone Screen | Document canvas with pinch-to-zoom and highlighted bounding boxes (`bbox_json`). |
| `/review-screen` | `ReviewScreen` | Root | Standalone Screen | Human-in-the-loop review interface for low-confidence OCR facts. |

---

## 3. Application Shell Architecture (`AppShell`)

`AppShell` (`lib/app/router/app_shell.dart`) controls the persistent frame of the application:

1. **Top Header (`_buildHeader`):**
   - Left: Atomic orbital `SwaivaLogo` (32x32) + "Swaiva" title (Manrope, 20px, bold) + "PRIVATE HEALTH MEMORY" subtitle (DM Mono, 7px). Tapping navigates to Branch 0 (`/home`).
   - Right: Two circular icon buttons (`SwaivaIconButton`, 39x39):
     - Shield button (`Icons.shield_outlined`): navigates to Branch 4 (`/you`).
     - Bell button (`Icons.notifications_none_rounded`): presents an informative SnackBar: *"All data is private and encrypted on-device."*
2. **Greeting Bar (`_buildGreeting`):**
   - Left: Dynamic greeting text (e.g. *"Good morning, Alex"*).
   - Right: Real-time formatted date in uppercase monospace (e.g. *"MONDAY · 23 NOVEMBER"*).
3. **Adaptive Floating Action Button (`_buildFab`):**
   - Positioned at `bottom: 96, right: 22`.
   - Dimensions: 54x54, border radius 19px.
   - Styling: Blue gradient (`#B4D7FF` to `#8FB9F5`), double layered glow shadow (`#6FB1FF`).
   - Visibility: **Only visible on Home (`0`) and Timeline (`1`) tabs**.
   - Action: Opens the "Add a record" modal sheet (`DocumentIngestionService.showAddRecordSheet`).
4. **Frosted Glass Floating Bottom Navigation Bar (`_buildBottomNav`):**
   - Positioned at `bottom: 12, left: 14, right: 14`.
   - Dimensions: Height 70px, border radius 24px.
   - Styling: Frosted glass container with backdrop filter blur (`sigmaX: 18, sigmaY: 18`), dark background `rgba(15, 24, 33, 0.9)`, border `1px solid rgba(202, 221, 239, 0.17)`.
   - Items: 5 tabs with custom icons, active animated container pill, and label:
     - 0: Home (`Icons.home_outlined` / `Icons.home_rounded`)
     - 1: Timeline (`Icons.history_edu_outlined` / `Icons.history_edu_rounded`)
     - 2: Trends (`Icons.auto_graph_outlined` / `Icons.auto_graph_rounded`)
     - 3: Ask & Prep (`Icons.auto_awesome_outlined` / `Icons.auto_awesome_rounded`)
     - 4: You (`Icons.person_outline_rounded` / `Icons.person_rounded`)
   - Visibility: **Automatically hidden when on Ask & Prep (`3`)** to ensure keyboard and prompt input field have unobstructed bottom dock space.

---

## 4. State Management & Data Flow Architecture

The application uses **Riverpod (v2.6.1)** for unidirectional state flow. Providers are scoped globally in `ProviderScope` within `main.dart`.

```mermaid
flowchart TD
    subgraph StorageSecurity [Storage & Security Infrastructure]
        DB[databaseProvider: AppDatabase]
        Vault[encryptedVaultProvider: EncryptedVault]
        Bio[biometricServiceProvider: BiometricService]
        Lock[appLockProvider: AppLockNotifier]
        Dict[biomarkerDictionaryProvider: BiomarkerDictionary]
    end

    subgraph DataRepositories [Repositories & Domain Services]
        Repo[documentVaultRepositoryProvider: DocumentVaultRepository]
        ModelMgr[localAiModelManagerProvider: LocalAiModelManager]
        BriefSvc[VisitBriefService]
        ToolDisp[QaToolDispatcher]
        QAEngine[GroundedQaService]
    end

    subgraph PresentationNotifiers [UI Presentation State]
        DocList[documentListProvider: DocumentListNotifier]
        FilterChip[selectedFilterChipProvider: StateProvider<String>]
        AbnormalFilter[abnormalOnlyFilterProvider: StateProvider<bool>]
        ChatNotifier[chatNotifierProvider: ChatNotifier]
    end

    DB --> Repo
    Vault --> Repo
    Repo --> DocList
    FilterChip --> DocList
    AbnormalFilter --> DocList

    Bio --> Lock
    Lock --> AppLockGuard

    Dict --> ToolDisp
    DB --> ToolDisp
    ToolDisp --> QAEngine
    ModelMgr --> QAEngine
    DB --> QAEngine
    QAEngine --> ChatNotifier
```

### Key Riverpod Providers

| Provider Identifier | Type | Scope | Responsibility |
|---|---|---|---|
| `databaseProvider` | `Provider<AppDatabase>` | Singleton | Access to SQLite relational database and DAOs |
| `encryptedVaultProvider` | `Provider<EncryptedVault>` | Singleton | AES-256-GCM file encryption/decryption engine |
| `biometricServiceProvider` | `Provider<BiometricService>` | Singleton | Hardware biometric verification & timeout manager |
| `appLockProvider` | `StateNotifierProvider<AppLockNotifier, AppLockState>` | App-wide | Biometric lock status (`isLocked`, `isEnabled`, `isAuthenticating`) |
| `documentVaultRepositoryProvider` | `Provider<DocumentVaultRepository>` | Domain | Ingestion, export, deletion, and wipe operations |
| `documentListProvider` | `StateNotifierProvider<DocumentListNotifier, List<DocumentEntry>>` | Presentation | Active document list filtered by chip and abnormality |
| `selectedFilterChipProvider` | `StateProvider<String>` | Presentation | Active category filter ('All', 'Lab Reports', 'Prescriptions', etc.) |
| `abnormalOnlyFilterProvider` | `StateProvider<bool>` | Presentation | Toggle state for filtering to abnormal out-of-range records |
| `biomarkerDictionaryProvider` | `FutureProvider<BiomarkerDictionary>` | Domain | Asynchronously loaded JSON biomarker normalizer dictionary |
| `localAiModelManagerProvider` | `StateNotifierProvider<LocalAiModelManager, ModelManagerState>` | Domain | On-device Gemma model download progress & status |
| `chatNotifierProvider` | `StateNotifierProvider<ChatNotifier, ChatState>` | Presentation | Chat conversation messages, thinking status, & QA dispatcher |

---

## 5. Security & Ingress Boundary

1. **AppLockGuard:** Wraps the entire `MaterialApp.router` in `app.dart`. Monitors `WidgetsBindingObserver` lifecycle states. When the app is paused, a timestamp is captured; on resume, if $\ge 60$ seconds have elapsed, `appLockProvider` transitions to `isLocked: true`. While locked, `FocusScope` disables interaction and renders `LockScreen` as a blocking overlay.
2. **Encrypted File Vault:** All incoming documents (PDF, JPG, PNG) are written to disk encrypted with AES-256-GCM. Unencrypted temporary bitmaps created during OCR are deleted immediately after processing.
3. **Privacy Firewall:** When escalating a query to Google Cloud Run Relay, the outgoing context is scrubbed of all Indian PII (Aadhaar, UHID, Doctor names, phone numbers, addresses). A blocking sheet (`DisclosureModal`) presents the exact scrubbed payload and requires the user to tap "Approve & Send Once".
