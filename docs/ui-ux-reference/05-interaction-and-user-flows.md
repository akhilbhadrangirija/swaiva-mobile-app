# 05. Interaction and User Flows

This document details the primary end-to-end user journeys through Swaiva, mapping triggers, inputs, validation rules, state transitions, API/database interactions, and error handling.

---

## 1. Journey 1: First-Time Cold Start & Biometric Vault Shield

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant App as Swaiva App
    participant Guard as AppLockGuard
    participant Bio as BiometricService
    participant Key as KeystoreProvider
    participant DB as AppDatabase
    participant Shell as AppShell (Timeline)

    User->>App: Cold Launch Application
    App->>DB: Open/Create SQLite database (PRAGMA foreign_keys=ON)
    App->>Bio: Check isAppLockEnabled()
    Bio->>Key: Read biometric lock preference from SecureStorage
    Key-->>Bio: Returns true (default enabled)
    App->>Guard: Mount root UI with isLocked = true
    Guard->>User: Display SCR-00 LockScreen (Pulsing Fingerprint)
    
    alt User touches Fingerprint button
        User->>Guard: Tap Fingerprint Circle
        Guard->>Bio: authenticate("Unlock Swaiva Encrypted Vault")
        Bio->>User: System BiometricPrompt / Face ID / Device PIN
        
        alt Authentication Success
            User->>Bio: Valid Biometric / PIN supplied
            Bio-->>Guard: return true
            Guard->>App: Transition AppLockState(isLocked: false)
            Guard->>Shell: Reveal underlying /timeline view
        else Authentication Cancelled / Rejected
            User->>Bio: Mismatched finger or cancel
            Bio-->>Guard: return false
            Guard->>User: Display Red Error Pill ("Authentication failed. Touch fingerprint icon to try again.")
        end
    end

    opt Inactivity Auto-Lock
        User->>App: Sends app to background for >= 60 seconds
        App->>Bio: onAppPaused(timestamp)
        Note over User, App: 60+ seconds elapse
        User->>App: Resumes app to foreground
        App->>Bio: onAppResumed()
        Bio-->>Guard: Elapsed >= 60s -> set isLocked = true
        Guard->>User: Re-displays SCR-00 LockScreen
    end
```

### Flow Specifications
* **Starting State:** Cold launch or resume after 60s in background.
* **Exit Outcome:** Vault unlocked, navigates to initial route `/timeline`.
* **Failure / Edge Case:** Hardware biometrics unavailable $\to$ system falls back to device lock pattern/PIN. If cancelled, app remains blocked behind `LockScreen`.

---

## 2. Journey 2: Document Ingestion & On-Device OCR Pipeline

```mermaid
flowchart TD
    Start[User taps FAB on Timeline or 'Add a report' on Home] --> Sheet[MOD-01 Add Record Bottom Sheet Opens]
    
    Sheet --> Choice{User Selection}
    
    Choice -->|Scan Document| Camera[ML Kit Document Scanner UI]
    Choice -->|Import PDF/Image| Picker[System FilePicker: PDF, JPG, PNG]
    Choice -->|Load Sample Reports| Demo[Seed 3 Demo Reports in SQLite]
    
    Camera -->|User captures pages| EncryptBytes[Read Bytes & Encrypt with AES-256-GCM]
    Picker -->|User selects 1+ files| EncryptBytes
    
    EncryptBytes --> SaveDoc[Insert row in documents table with status=QUEUED]
    SaveDoc --> Extract[Trigger LocalDocumentExtractor]
    
    subgraph OCRExtractionPipeline [LocalDocumentExtractor Pipeline]
        Extract --> Raster[Rasterize PDF Pages to Bitmaps via Printing.raster]
        Raster --> TextRec[ML Kit Text Recognition v2: TextLines & Bounding Boxes]
        TextRec --> Match[BiomarkerDictionary: Match Aliases -> Canonical LOINC Code]
        Match --> Parse[Regex Value & Unit Parser + Reference Range Extraction]
        Parse --> Verify[OCRTokenVerifier: Cross-check numbers against raw OCR tokens]
        Verify --> ConfCalc{Confidence >= 0.85?}
        ConfCalc -->|Yes| FlagNorm[Status: VERIFIED]
        ConfCalc -->|No| FlagRev[Status: NEEDS_REVIEW]
    end
    
    FlagNorm --> DBInsert[Batch Insert observations & medications in SQLite]
    FlagRev --> DBInsert
    DBInsert --> UpdateStatus[Update documents status: VERIFIED / NEEDS_REVIEW]
    UpdateStatus --> Refresh[documentListProvider.refresh]
    Refresh --> Timeline[User navigated to /timeline with new document card]
```

### Flow Specifications
1. **Trigger:** Floating Action Button tap on Home or Timeline.
2. **Inputs:** Camera capture stream or selected files (`.pdf`, `.jpg`, `.jpeg`, `.png`).
3. **Validation:** File MIME type validation via `mime.dart`; corrupt files caught and marked with `ProcessingStatus.failed`.
4. **Data Impact:**
   - Encrypted binary stored at `docs/{doc_id}.enc`.
   - 1 row in `documents`.
   - $N$ rows in `observations` with bounding boxes `[left, top, right, bottom]`.
   - $M$ rows in `medications`.
5. **Success Feedback:** SnackBar: *"Report scanned and X facts extracted to vault!"*.

---

## 3. Journey 3: Timeline Navigation, Search, and Filtering

```mermaid
flowchart TD
    Timeline[SCR-02 TimelineScreen Active] --> Action{User Action}
    
    Action -->|Tap Filter Pill| Filter[Filter: All / Labs / Meds / Visits / Out of range]
    Action -->|Type in Search Bar| Search[Real-time Client Query]
    Action -->|Tap Document Card| ViewDoc[Navigate to SCR-08 Provenance Viewer]
    Action -->|Tap Abnormal Badge| CheckConf{Confidence >= 0.85?}
    Action -->|Tap More Menu -> Delete| Delete[Open MOD-03 Delete Sheet]
    
    Filter --> UpdateList[Re-query SQLite / Filter Document List]
    Search --> SearchSQL[Filter by Title, Provider, Biomarkers, and Drugs]
    
    CheckConf -->|Yes| ViewDoc
    CheckConf -->|No| ReviewScreen[Navigate to SCR-09 Human-in-the-Loop Review Screen]
    
    Delete --> ConfirmDelete[User taps red 'Delete Document']
    ConfirmDelete --> DeleteVault[EncryptedVault.deleteFile + SQL CASCADE Delete]
    DeleteVault --> RefreshTimeline[Refresh Timeline Feed]
```

---

## 4. Journey 4: Longitudinal Trends & Source Deep Dive

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant Trends as SCR-03 TrendsScreen
    participant Chart as BiomarkerTrendChart
    participant Calc as TrendCalculator
    participant Provenance as SCR-08 ProvenanceViewerScreen

    User->>Trends: Navigate to /trends (via Bottom Nav or Home card)
    Trends->>Calc: computeTrends(allObservations, minCount: 2)
    Calc-->>Trends: List of BiomarkerTrendSummary
    Trends->>User: Render Trend Cards (Compact View with Sparklines)
    
    User->>Chart: Tap Trend Card (e.g. HbA1c)
    Chart->>Chart: Toggle _isExpanded = true
    Chart->>User: Animate open Full LineChart, Metrics Grid, and Readings List
    
    User->>Chart: Tap specific reading (e.g. "15 Jan 2026 · HbA1c 6.8% · page 1")
    Chart->>Provenance: context.push('/provenance-viewer', extra: {docId, pageNum: 1, highlightBbox})
    Provenance->>Provenance: Load decrypted document bitmap
    Provenance->>User: Pan to exact bounding box with glowing electric blue highlight
```

---

## 5. Journey 5: Cited Health Q&A (Deterministic Tool Path)

```mermaid
flowchart TD
    UserQ[User enters query in Ask & Prep: 'How has my sugar changed across last 3 reports?'] --> Dispatcher[QaToolDispatcher.tryDispatch]
    
    Dispatcher --> IntentCheck{Matches deterministic tool?}
    
    IntentCheck -->|Yes: get_test_history| ToolA[Execute Tool 1: Query SQLite for GLUCOSE_FASTING / HBA1C]
    IntentCheck -->|Yes: get_out_of_range| ToolB[Execute Tool 2: Query SQLite for abnormal_flag != NORMAL]
    IntentCheck -->|No: Open-ended| Fallback[Proceed to On-Device LLM or FTS Search]
    
    ToolA --> TrendCalc[Compute Delta & Percent Change with TrendCalculator]
    TrendCalc --> Citations[Construct CitedFact list with documentId, pageNum, bbox]
    Citations --> Response[Build StructuredHealthResponse]
    
    Response --> Render[Render HealthChatMessage in Conversation Stream]
    Render --> UIComponents[Display: ModelAttributionBadge + Explanation + LabTrendSection + SourceCitationSection + MedicalDisclaimerCard]
```

---

## 6. Journey 6: Opt-In Cloud AI Escalation & Privacy Firewall Flow

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant Chat as SCR-04 AskPrepScreen
    participant PII as PiiScrubber
    participant Modal as MOD-02 DisclosureModal
    participant DB as AppDatabase
    participant Relay as Google Cloud Run Relay
    participant Gemini as Gemini 2.5 Flash

    User->>Chat: Tap "Review with Cloud AI (Zero-Retention Relay) ›"
    Chat->>PII: scrubRawText(prompt) + buildMinimizedPayload()
    PII->>PII: Redact Names, Phone (+91), Aadhaar, UHID, Doctor Names, Addresses
    PII-->>Chat: SanitizedPayload (rawMap, readableText, SHA-256 hash)
    Chat->>Modal: Open DisclosureModal.show(payload, intent: 'COMPLEX_QA')
    Modal->>User: Present blocking zero-trust review sheet
    
    alt User taps "Approve & Send Once"
        User->>Modal: Tap Approve
        Modal->>DB: Insert cloud_consent_logs (decision: APPROVED_ONCE, hash, timestamp)
        Modal-->>Chat: return true
        Chat->>Relay: POST /v1/reason (Minified JSON Context, zero PII)
        Relay->>Gemini: Stream prompt to Gemini 2.5 Flash
        Gemini-->>Relay: Return synthesized cited clinical answer
        Relay-->>Chat: Return response payload
        Chat->>DB: Insert assistant message with engine: cloudRelayGeminiFlash
        Chat->>User: Render Cloud AI response in chat with Cloud Badge
    else User taps "Cancel"
        User->>Modal: Tap Cancel
        Modal->>DB: Insert cloud_consent_logs (decision: CANCELLED, hash, timestamp)
        Modal-->>Chat: return false
        Chat->>User: Request aborted; zero bytes transmitted
    end
```

---

## 7. Journey 7: Doctor Visit Preparation & PDF Brief Export

```mermaid
flowchart TD
    Start[User taps 'Prepare for visit' suggestion in chat or header icon] --> Switch[AskPrepScreen switches to SCR-05 Doctor Visit Prep view]
    
    Switch --> Svc[VisitBriefService.buildBrief timeframe: last6Months]
    Svc --> Query[Query observations, abnormal trends, medications, and events]
    Query --> Questions[Deterministically generate 3-5 clinician clarifying questions]
    Questions --> RenderBrief[Render Visit Brief PaperCard with Key Highlights]
    
    RenderBrief --> TimeframeChoice{User changes timeframe?}
    TimeframeChoice -->|Tap 3M / 1Y / All| Recompute[Re-run buildBrief with new timeframe]
    Recompute --> RenderBrief
    
    RenderBrief --> PDFTap[User taps 'Export 1-Page PDF Brief']
    PDFTap --> GenPDF[VisitBriefService.generatePdfBytes pure Dart pdf package]
    GenPDF --> Layout[Build Vector A4 Page: Header, Patient Summary, Abnormal Biomarkers, Meds, Questions, Safety Disclaimer]
    Layout --> Print[Printing.layoutPdf: Opens Native Android Print / Share Dialog]
```

---

## 8. Journey 8: Human-in-the-Loop Low-Confidence Fact Review

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant Timeline as SCR-02 TimelineScreen
    participant Review as SCR-09 ReviewScreen
    participant DB as AppDatabase

    Note over Timeline: Document has fact with confidence < 0.85
    Timeline->>User: Displays Amber "NEEDS REVIEW" badge on card
    User->>Timeline: Tap abnormal observation badge
    Timeline->>Review: context.push('/review-screen', extra: observation)
    Review->>User: Display Amber Warning Banner + Form Fields (Test Name, Value, Unit, Ref Range)
    
    User->>Review: Edit/Verify values (e.g. adjust 110 to 112 mg/dL)
    User->>Review: Tap "Save to vault"
    Review->>DB: updateObservation(is_user_verified: 1, confidence: 1.0, updated fields)
    Review->>User: SnackBar: "Fact verified and saved to encrypted vault."
    Review-->>Timeline: Navigator.pop(context, true)
    Timeline->>Timeline: documentListProvider.refresh()
```

---

## 9. Journey 9: Vault Portability Export & Cryptographic Wipe

```mermaid
flowchart TD
    UserCenter[SCR-06 Privacy & Vault Center Active] --> Action{User Selection}
    
    Action -->|Tap 'Export all data'| Export[DocumentVaultRepository.exportAllData]
    Export --> Gather[Query all tables: documents, observations, medications, events, consent logs]
    Gather --> JSON[Serialize to swaiva_export.json]
    JSON --> DecryptDocs[Decrypt all original files into /files directory]
    DecryptDocs --> DoneExport[SnackBar: 'Export complete: written to temporary directory']
    
    Action -->|Tap 'Wipe vault'| WipeModal[MOD-04 Wipe Vault Confirmation Sheet Opens]
    WipeModal --> Warn[Displays destructive red warning]
    Warn --> ConfirmWipe{User taps red 'Wipe vault'?}
    ConfirmWipe -->|Yes| WipeRepo[DocumentVaultRepository.wipeVault]
    WipeRepo --> Overwrite[EncryptedVault.wipeVault: Overwrite file bytes with zeros & delete]
    Overwrite --> ClearDB[AppDatabase.wipeAllData: DELETE FROM all tables]
    ClearDB --> Fresh[Vault is empty; Timeline returns to clean empty slate]
    ConfirmWipe -->|Cancel| Abort[Modal dismissed; zero data modified]
```
