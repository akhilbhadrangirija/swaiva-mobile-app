# 09. Redesign Implementation Checklist & Feature Parity Matrix

This document provides a comprehensive verification matrix and implementation checklist designed for developers and AI agents rebuilding the Swaiva user interface. It ensures that any new visual presentation preserves **100% of existing functionality, data contracts, and safety guardrails**.

---

## 1. Feature Parity Matrix

| Feature ID | Feature Name | Original Screen | Original Behavior | Required Interaction | Backend Dependency | State Dependency | Validation Requirements | Parity Status |
|---|---|---|---|---|---|---|---|---|
| **FEAT-00.1** | Biometric App Lock on Launch | SCR-00 LockScreen | Displays lock screen on cold start; prevents underlying focus | Touch fingerprint icon | `BiometricService.authenticate` | `appLockProvider.isLocked` | Hardware biometrics or device PIN/pattern | Documented |
| **FEAT-00.2** | 60-Second Auto-Lock | SCR-00 LockScreen | Auto-locks vault after $\ge 60$s in background | Send to background, wait 60s, resume | `AppLockGuard` lifecycle observer | `appLockProvider` | Timestamp delta $\ge 60,000$ ms | Documented |
| **FEAT-00.3** | Lock Vault Manually | SCR-06 Privacy Center | Immediately shields records behind biometric prompt | Tap "Lock vault now" row | `appLockProvider.notifier.lock` | `appLockProvider` | Only available when biometric lock enabled | Documented |
| **FEAT-01.1** | Camera Document Scan | MOD-01 Add Record | Launches ML Kit doc scanner, auto-crops, encrypts | Tap "Scan report" | `GoogleMlKitDocumentScanner` | `documentListProvider` | Valid camera images; AES-256 encryption | Documented |
| **FEAT-01.2** | File Import (PDF/Image) | MOD-01 Add Record | Opens FilePicker for PDF, JPG, PNG; encrypts to vault | Tap "Upload PDF/image" | `FilePicker.platform.pickFiles` | `documentListProvider` | MIME type check; multi-file support | Documented |
| **FEAT-01.3** | Seed Demo Data | SCR-02 Empty State | Seeds 3 multi-panel lab reports (HbA1c, Glucose, Lipids) | Tap "Load Sample Lab Reports" | `DocumentVaultRepository.seedDemoData` | `documentListProvider` | Only allowed when vault is empty | Documented |
| **FEAT-01.4** | Single Document Delete | SCR-02 / SCR-08 | Permanently deletes encrypted file and cascades DB rows | Tap "Delete Document" in popup | `DocumentVaultRepository.deleteDocument` | `documentListProvider` | Confirmation modal MOD-03 required | Documented |
| **FEAT-01.5** | Full Vault Data Export | SCR-06 Privacy Center | Exports `swaiva_export.json` + decrypted original files | Tap "Export all data" | `DocumentVaultRepository.exportAllData` | None | Writes to app temporary directory | Documented |
| **FEAT-01.6** | Cryptographic Vault Wipe | SCR-06 Privacy Center | Overwrites file bytes with zeros & deletes all SQL rows | Tap "Wipe vault" | `DocumentVaultRepository.wipeVault` | `documentListProvider` | Confirmation modal MOD-04 required | Documented |
| **FEAT-02.1** | On-Device OCR Pipeline | Background / Banner | Rasterizes PDF pages at 150 DPI, extracts text lines | Automatic upon ingestion | `LocalDocumentExtractor` | `_isIngesting`, `_isExtracting` | ML Kit Text Recognition v2 | Documented |
| **FEAT-02.2** | Biomarker Normalization | Background / DB | Maps Indian aliases to canonical codes (e.g. `HBA1C`) | Automatic during OCR | `BiomarkerDictionary` | `biomarkerDictionaryProvider` | `biomarker_dictionary.json` dictionary | Documented |
| **FEAT-02.3** | Numeric Token Verification | Background / Review | Cross-checks numbers against raw OCR tokens | Automatic during OCR | `OcrTokenVerifier` | Observation confidence | Flag $< 0.85$ triggers `NEEDS_REVIEW` | Documented |
| **FEAT-02.4** | Human-in-the-Loop Review | SCR-09 ReviewScreen | Manual editing form for test name, value, unit, range | Tap low-confidence observation badge | `AppDatabase.updateObservation` | `documentListProvider` | Sets `is_user_verified = 1`, `confidence = 1.0` | Documented |
| **FEAT-03.1** | Biomarker Trend Calculation| SCR-03 TrendsScreen | Computes deltas, % change, and earliest/latest shifts | Tap "Trends" tab | `TrendCalculator.computeTrends` | `documentListProvider` | Requires $\ge 2$ readings per biomarker | Documented |
| **FEAT-03.2** | Expandable Trend Details | SCR-03 TrendsScreen | Toggles 150px LineChart, metrics grid, source readings | Tap any trend card | `fl_chart` LineChart | `_isExpanded` state | Reference range dashed guide bands | Documented |
| **FEAT-04.1** | Deterministic Tool Dispatch| SCR-04 Ask & Prep | Intercepts value queries to call local SQL tools | Type or tap suggested question | `QaToolDispatcher.tryDispatch` | `chatNotifierProvider` | Answers from DB; zero hallucination | Documented |
| **FEAT-04.2** | Source-Cited Evidence Link | SCR-04 & SCR-08 | Tapping citation chip opens PDF canvas at exact bbox | Tap citation chip in chat bubble | `ProvenanceViewerScreen` | Navigation extra params | Normalized coordinates `[l, t, r, b]` | Documented |
| **FEAT-05.1** | Emergency Triage Deflection | SCR-04 Ask & Prep | Detects chest pain, stroke, breathing emergency | Type emergency keyword | `SafetyGuardrail.evaluateEmergency` | `chatNotifierProvider` | Bypasses LLM; shows red emergency banner | Documented |
| **FEAT-05.2** | Non-SaMD Disclaimers | All screens & PDF | Educational framing; non-diagnostic notice | Automatic footer rendering | `AppConstants.generalSafetyDisclaimer` | None | Mandatory on all AI responses and exports | Documented |
| **FEAT-06.1** | Doctor Visit Brief Builder | SCR-05 Visit Prep | Builds 3M/6M/1Y summary of abnormal tests & meds | Tap "Prepare for visit" in chat | `VisitBriefService.buildBrief` | `_prepTimeframe` | Generates 3-5 clinician questions | Documented |
| **FEAT-06.2** | 1-Page Vector PDF Export | SCR-05 Visit Prep | Generates publication-grade A4 PDF using Dart | Tap "Export 1-Page PDF Brief" | `VisitBriefService.generatePdfBytes` | `Printing.layoutPdf` | Native print spooler integration | Documented |
| **FEAT-07.1** | PII Scrubbing | Background / MOD-02 | Redacts Aadhaar, Phone, UHID, Doctor names, PIN | Trigger Cloud Relay request | `PiiScrubber.scrubRawText` | None | Indian medical PII regex filters | Documented |
| **FEAT-07.2** | Privacy Firewall Disclosure | MOD-02 Disclosure | Blocking sheet showing sanitized payload & hash | Tap "Review with Cloud AI" | `DisclosureModal.show` | `cloud_consent_logs` table | Explicit "Approve & Send Once" required | Documented |
| **FEAT-07.3** | Audit History Ledger | SCR-07 Audit History | Immutable list of approved/cancelled cloud requests | Tap "Privacy & audit history" | `AppDatabase.getAllConsentLogs` | None | Shows SHA-256 hash & plain English text | Documented |
| **FEAT-08.1** | Gemma 4 (2B) Downloader | SCR-06 Privacy Center | Downloads 2.58 GB LiteRT offline model weights | Tap "Download Gemma 4" | `LocalAiModelManager.startDownload` | `localAiModelManagerProvider` | Wi-Fi toggle, progress bar, cancel | Documented |

---

## 2. Hidden & Easily Missed Implementation Details

When redesigning the user interface, developers frequently miss nuanced behaviors embedded in the code. Ensure the following 14 details are preserved:

1. **Selective Shell Navigation Visibility:**
   - In `AppShell`, both the **Top Header** and the **Floating Bottom Navigation Bar** are **hidden** when `currentIndex == 3` (`/ask-prep`). This is required so that the multi-line question input field and soft keyboard occupy the full bottom viewport without being obscured.
2. **Selective FAB Visibility:**
   - The Floating Action Button is **only visible on Branch 0 (Home) and Branch 1 (Timeline)**. It is hidden on Trends (`2`), Ask & Prep (`3`), and You (`4`).
3. **Dual Routing on Observation Badges:**
   - On `TimelineScreen`, tapping an abnormal biomarker badge executes a conditional check:
     - If `confidence < 0.85` and `!isUserVerified` $\to$ navigates to `SCR-09 ReviewScreen` (`/review-screen`).
     - If `confidence >= 0.85` or `isUserVerified` $\to$ navigates directly to `SCR-08 ProvenanceViewerScreen` (`/provenance-viewer`) with highlighted bounding box coordinates.
4. **App Lock Focus Scope Blocking:**
   - In `AppLockGuard`, when `isLocked == true`, the underlying child widget is wrapped in `FocusScope(canRequestFocus: false)` and `IgnorePointer(ignoring: true)`. This prevents accessibility tools or keyboard tabs from reaching underlying medical data while locked.
5. **Real-Time Client-Side Multi-Entity Search:**
   - The search bar on `TimelineScreen` does not merely search document titles; it simultaneously searches provider names, extracted observation raw test names, canonical LOINC codes, values with units, and prescribed generic/brand drug names.
6. **Timeline Date Grouping & Glowing Node Termination:**
   - Documents are grouped by `Month Year` (e.g. *"JANUARY 2026"*). The vertical connecting line terminates early on the last document card of each group (`isLastInGroup == true`).
7. **Two-Layer Answer Strategy in Chat:**
   - The chat system in `AskPrepScreen` checks `QaToolDispatcher.tryDispatch` first. If the user asks for a value or trend (e.g. *"What was my last glucose?"*), it bypasses generative LLMs entirely and constructs a response using deterministic SQLite queries.
8. **Emergency Triage Deflection:**
   - If a prompt mentions acute symptoms (*"chest pain"*, *"stroke"*), the system aborts normal processing and returns an emergency triage notice.
9. **Outbound 32 KB Budget Constraint:**
   - In `CloudRelayClient`, outbound payloads are strictly capped at 32,768 bytes. If payload serialization exceeds this limit, the request is rejected client-side.
10. **Stateless Cloud Relay:**
    - The Google Cloud Run Relay does not persist prompts, payloads, or IP addresses to Cloud SQL, Firestore, Cloud Storage, or disk.
11. **Indian PII Redaction:**
    - `PiiScrubber` handles Indian-specific mobile prefixes (`+91`), 12-digit Aadhaar formats, hospital UHIDs, and 6-digit postal PIN codes.
12. **Vector A4 PDF Printing Integration:**
    - The visit brief export generates a strict single-page vector A4 PDF using the pure Dart `pdf` package, which is delivered directly to the Android print spooler via `Printing.layoutPdf` without network egress.
13. **Cryptographic Zero-Overwriting on Wipe:**
    - In `EncryptedVault.wipeVault()`, file bytes are overwritten with random/zero data before unlinking to prevent flash memory forensic recovery.
14. **Demo Data Seed Idempotence:**
    - `seedDemoData()` checks if the database already contains documents; it only populates demo reports if the vault is completely clean.

---

## 3. Redesign Verification Checklist

Use this checklist during UI acceptance testing:

- [ ] **Lock Screen:**
  - [ ] App launches into biometric lock screen on cold start.
  - [ ] Biometric fingerprint circle pulses during authentication.
  - [ ] Mismatched fingerprint shows error notice without crashing.
  - [ ] Backgrounding app for 60 seconds re-engages lock screen.
- [ ] **Home Dashboard:**
  - [ ] Hero card renders orbital graphic and Swaiva logo.
  - [ ] "Scan report" launches camera scanner; "Upload PDF/image" launches file picker.
  - [ ] Ingestion progress banner displays real-time status.
  - [ ] Story paper card displays featured trend with canvas sparkline and 3M/6M/1Y tabs.
  - [ ] Recently connected paper card lists up to 3 recent records with doc type icons.
- [ ] **Timeline Feed:**
  - [ ] Records grouped chronologically by month headers.
  - [ ] Vertical timeline connector line links cards with glowing electric dots.
  - [ ] Filter pills (`All`, `Labs`, `Meds`, `Visits`, `Out of range`) filter records immediately.
  - [ ] Search bar queries across document titles, providers, tests, and medications.
  - [ ] Documents with 0 extracted facts show "EXTRACT FACTS" button.
  - [ ] Abnormal observations display high (▲) or low (▼) badges.
  - [ ] Low-confidence facts navigate to Review screen; high-confidence facts navigate to Provenance viewer.
  - [ ] Deleting a document prompts confirmation and deletes file and DB rows.
- [ ] **Trends:**
  - [ ] Biomarkers appearing in $\ge 2$ reports display trend summary cards.
  - [ ] Compact card displays deltas and mini sparkline.
  - [ ] Tapping card expands to show 150px interactive chart, 2-column metrics grid, and readings list.
  - [ ] Tapping any individual reading opens Provenance viewer with highlighted bounding box.
- [ ] **Ask & Prep (Chat):**
  - [ ] Bottom navigation and shell header are hidden.
  - [ ] Empty state renders sparkle icon and 4 suggested question cards.
  - [ ] Quick chips above prompt bar populate input field.
  - [ ] Assistant response separates model attribution, explanation, lab trends, calculations, citations, and disclaimer.
  - [ ] Tapping source citation opens Provenance viewer.
  - [ ] "Review with Cloud AI" opens blocking Privacy Firewall modal.
- [ ] **Doctor Visit Prep:**
  - [ ] Accessible via chat suggestion or top header icon.
  - [ ] Timeframe tabs (`3M`, `6M`, `1Y`, `All`) update summary dynamically.
  - [ ] Deterministically generates 3-5 clarifying clinician questions.
  - [ ] "Export 1-Page PDF Brief" generates single-page A4 PDF and opens native print preview.
- [ ] **Privacy & Vault Center:**
  - [ ] Displays on-device vault record count.
  - [ ] Biometric app lock toggle persists preference to secure storage.
  - [ ] "Lock vault now" immediately triggers lock screen.
  - [ ] Gemma 4 AI card shows download progress, active indicator, or delete button.
  - [ ] "Privacy & audit history" lists all past cloud disclosures with hashes.
  - [ ] "Export all data" writes `swaiva_export.json` and decrypted files.
  - [ ] "Wipe vault" presents red warning sheet and clears all data.
- [ ] **Provenance Viewer:**
  - [ ] Renders document canvas with pinch-to-zoom and pan.
  - [ ] Multi-page selector pills switch pages seamlessly.
  - [ ] Highlighted bounding box displays electric blue border, glow, and value tag.
- [ ] **Review Screen:**
  - [ ] Flagged low-confidence facts show amber warning.
  - [ ] Form fields for test name, numeric value, unit, and reference range are editable.
  - [ ] Saving updates SQLite row to `is_user_verified = 1`, `confidence = 1.0`.
