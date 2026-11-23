# 03. Screen Specifications

This document contains exhaustive, component-level specifications for all 10 screens and 7 modals/dialogs in Swaiva. It details the visual layout from top to bottom, child widget hierarchies, user interactions, and all state permutations (initial, empty, loading, error, success).

---

## SCR-00: Biometric Vault Lock Screen

* **Component:** `LockScreen` (`lib/features/privacy_firewall/presentation/lock_screen.dart`)
* **Trigger:** Managed by `AppLockGuard` (`lib/features/privacy_firewall/presentation/widgets/app_lock_guard.dart`). Displayed on app cold launch and after $\ge 60$ seconds of background inactivity.
* **Authentication Method:** Hardware Biometrics (Fingerprint / Face ID) via Android BiometricPrompt with device PIN/pattern fallback.

### Visual Hierarchy & Layout (Top to Bottom)

1. **Background Canvas:** Fullscreen dark canvas (`#0B0E12`) with an ambient radial gradient centered at `Alignment(0.0, -0.24)` (circle at 50% width, 38% height), transitioning from `rgba(52, 121, 185, 0.25)` to `#0B0E12`.
2. **Spacer (flex: 2)**
3. **Atomic Logo:** Vector `SwaivaLogo` (size: 46x46, color: `#B4D7FF`).
4. **Lock Title:** RichText heading (Manrope, 28px, weight 500, letter spacing -1.2):
   - "Swaiva is " (color: `#DCE7EF`)
   - "locked." (color: `#89C6FF`, italic, weight 400).
5. **Description Copy:** Max width 260px, centered text:
   - *"Your vault is encrypted on this phone. Unlock with your fingerprint or device PIN."* (Manrope, 14px, height 1.5, color: `#8CA0B1`).
6. **Biometric Trigger Area:**
   - Fingerprint Action Circle: 74x74 circular container, border `1px solid rgba(111, 177, 255, 0.28)`, radial glow. Contains `Icons.fingerprint` (size 34, color: `#6FB1FF`).
   - Pulsing Animation: When `isAuthenticating == true`, an `AnimationController` pulses scale from `1.0` to `1.06` over 1000ms.
   - Microcopy below button:
     - Default: *"Touch to unlock"* (DM Mono, 10px, color: `#6FB1FF`).
     - Authenticating: *"Awaiting verification…"* (DM Mono, 10px, color: `#B6A2FF`).
7. **Error Notice (Conditional):** If `errorMessage != null`:
   - Red-tinted pill with `Icons.info_outline` (size 14) and error text (e.g. *"Authentication failed. Touch fingerprint icon to try again."*).
8. **Spacer (flex: 3)**
9. **Zero-Trust Security Badge (Bottom):**
   - Row with `Icons.shield_outlined` (size 14, color: `#3D9A7A`) + *"AES-256-GCM · ON-DEVICE ZERO TRUST"* (DM Mono, 9px, color: `#708596`).

### Screen States
* **Default Locked:** Fingerprint icon static; prompt ready.
* **Authenticating:** Fingerprint icon pulses with scale animation; microcopy reads *"Awaiting verification…"*.
* **Error / Rejected:** Biometric modal dismissed without success; red banner displayed; tapping the fingerprint icon re-invokes authentication.
* **Unlocked:** Screen instantly removed from the widget tree; underlying app content becomes active.

---

## SCR-01: Home / Health Overview Screen

* **Component:** `HomeScreen` (`lib/features/home/presentation/home_screen.dart`)
* **Route:** `/home` (Shell Branch 0)
* **Parent:** `AppShell` (Shell Header and Floating Bottom Nav visible; FAB visible).

### Visual Hierarchy & Layout (Top to Bottom)

#### 1. Hero Card ("Your health has a memory.")
* **Dimensions:** Minimum height 250px, border radius 30px, border `1px solid rgba(143, 197, 255, 0.13)`.
* **Background:** Linear gradient from top-left (`#101923`) through midpoint (`#0D1721`) to bottom-right (`#10233A`).
* **Visual Graphics:**
  - Ambient radial glow circle (200x200) at top-right (`rgba(111, 177, 255, 0.20)`).
  - Multi-axis Planetary Orbit Graphic (positioned at `bottom: -11, right: -16`, width 157, height 157):
    - Outer circular ring (157x157, border `rgba(111, 177, 255, 0.20)`).
    - Inner rotated ellipse 1 (120x96 rotated $+45^\circ$, border `rgba(182, 162, 255, 0.24)`).
    - Inner rotated ellipse 2 (85x110 rotated $-35^\circ$, border `rgba(111, 177, 255, 0.32)`).
    - Core glowing circle (54x54, color `rgba(111, 177, 255, 0.14)`, shadow radius 30) enclosing `SwaivaLogo` (size 30, color `#B4D7FF`).
* **Typography:**
  - Eyebrow: *"YOUR PRIVATE HEALTH MEMORY"* (DM Mono, 9px, letter spacing 1.08, color `#708596`).
  - H1 Display: *"Your health has a "* + *"memory."* (Manrope, 35px, height 1.04, letter spacing -2.1, italic blue `#89C6FF`).
  - Body: *"Records become one connected story, kept private on your device."* (Manrope, 14px, color `#9DB5C8`).
  - Privacy Chip: `Icons.lock_outline_rounded` (13px) + *"On-device by default"* (DM Mono, 9px, color `#8CA0B1`).

#### 2. Import Card ("Add a report")
* **Border:** Dashed rounded rectangle (`DashedRRectPainter`, stroke 1.2px, dash width 6px, space 4px, radius 22px, color `#B4D7FF`).
* **Background:** Subtle primary tint `rgba(180, 215, 255, 0.07)`, padding 15px.
* **Header Area:**
  - Title: *"Add a report"* (Manrope, 14px, bold, color `#DCE7EF`).
  - Subtitle: *"Lab PDFs, prescriptions, discharge notes · encrypted on arrival"* (Manrope, 12px, color `#71899C`).
* **Action Buttons Row:**
  - "Scan report" Button: Gradient background (`#B4D7FF` to `#8FB9F5`), shadow `#6FB1FF`, icon `Icons.camera_alt_outlined`, dark text `#0B0E12`. Invokes camera scanner.
  - "Upload PDF/image" Button: Outlined button with glass fill `rgba(255, 255, 255, 0.04)`, border `rgba(202, 221, 239, 0.20)`, icon `Icons.upload_file_outlined`. Invokes system FilePicker.
* **Ingestion Progress Banner (Conditional):** If `_isIngesting == true`, shows an inline banner with circular progress spinner and status (e.g. *"Encrypting scans into private vault…"*).

#### 3. Ask Teaser Card ("Ask your health history")
* **Styling:** Linear gradient background (`#274A68` to `#182B3D`), border radius 20px, border `rgba(202, 221, 239, 0.13)`.
* **Components:**
  - Left Icon Box: 42x42 container, gradient (`#27578E` to `#55497E`), icon `Icons.auto_awesome` (size 20, color `#D8CCFF`).
  - Middle Copy: *"Ask your health history"* (Manrope, 14px, bold) + *"Every answer links to original evidence"* (Manrope, 12px, muted).
  - Right Icon: `Icons.arrow_forward_rounded` (size 16, color `#708596`).
* **Interaction:** Tapping navigates to `/ask-prep`.

#### 4. The Shape of Change ("Your health story")
* **Container:** High-contrast light `PaperCard` (background: `#EDF3F8`, radius: 28px, padding: 19px).
* **Header Row:**
  - Left: Eyebrow *"THE SHAPE OF CHANGE"* (DM Mono, 9px, color `#60798D`) + Title *"Your health story"* (Manrope, 20px, bold `#1F3447`).
  - Right: Arrow icon button ↗ (`#155E9F`). Tapping navigates to `/trends`.
* **Metric Display:**
  - Canonical Code: (e.g. *"LDL"* or *"HBA1C"*, Manrope, 12px, `#526A7E`).
  - Value: Large metric (e.g. *"132.0 mg/dL"*, Manrope, 27px, bold `#1F3447`).
  - Delta Pill: (e.g. *"↘ 12.0%"* or *"↗ 8.5%"*, DM Mono, 9px, background `rgba(111, 177, 255, 0.17)`, color `#155E9F`).
* **Visual Chart:** Canvas `SparklineChart` (height: 80px, gradient fill underneath, smooth bezier curve).
* **Timeframe Selector:** Row of pill buttons: `3M`, `6M`, `1Y`. Active pill is dark slate (`#1F3447`) with white text.
* **Insight Box:**
  - Light blue tint container (`rgba(180, 215, 255, 0.18)`), border radius 14px.
  - Icon: 29x29 box with `Icons.auto_awesome` (color `#155E9F`).
  - Text: *"Worth reviewing"* + *"LDL changed by 14.0 mg/dL vs previous test."*
  - Badge: *"X SOURCES"* (DM Mono, 7.5px, bold `#155E9F`).
* **Empty State:** If fewer than 2 readings exist, shows an empty dashed container: *"Add a lipid or blood report to see how your biomarkers change over time."*

#### 5. Recently Connected ("Health timeline")
* **Container:** High-contrast light `PaperCard` (background: `#EDF3F8`, radius: 28px).
* **Header Row:**
  - Eyebrow *"RECENTLY CONNECTED"* + Title *"Health timeline"*.
  - Action: *"View all"* button (navigates to `/timeline`).
* **Document Rows (up to 3 items):**
  - Date Box: Month (DM Mono, 7px) + Day (DM Mono, 14px, bold).
  - Doc Type Icon Box: 34x34 box (blue tint for Lab Reports `Icons.science_outlined`, violet tint for Prescriptions `Icons.medication_outlined`).
  - Text: Document Title (bold 13px) + Provider Name (12px muted).
  - Status Badge: Red/Amber `SwaivaBadge` (*"REVIEW"*) if needs review, or doc type pill (e.g. *"LAB REPORT"*).
  - Interaction: Tapping row navigates to `/provenance-viewer` for that document.

---

## SCR-02: Connected History / Timeline Screen

* **Component:** `TimelineScreen` (`lib/features/timeline/presentation/timeline_screen.dart`)
* **Route:** `/timeline` (Shell Branch 1 - Initial Landing Route)
* **Parent:** `AppShell` (Header, Nav, and FAB visible).

### Visual Hierarchy & Layout (Top to Bottom)

1. **Extraction In-Progress Banner (Conditional):** If `_isExtracting == true`, displays top electric blue banner with spinner and status text (e.g. *"Extracting facts from 'Apollo Diagnostics'..."*).
2. **Page Header:**
   - Eyebrow: *"CONNECTED HISTORY"* (DM Mono, 9px, color `#708596`).
   - Title: *"Your health,\n"* + *"over time."* (Manrope, 35px, height 1.06, italic blue `#89C6FF`).
   - Subtitle: *"Explore every record as part of one connected story."* (Manrope, 14px, color `#8CA0B1`).
3. **Filter Pills Carousel:** Horizontal scrollable row of pill chips:
   - Pills: `All`, `Labs`, `Meds`, `Visits & discharge`, `Out of range`.
   - Inactive: dark glass `rgba(255, 255, 255, 0.04)`, border `rgba(202, 221, 239, 0.12)`, text `#869AA9`.
   - Active: Solid pastel blue (`#B4D7FF`), text `#0B0E12`.
4. **Search Bar:**
   - 16px border radius, glass fill, border `rgba(202, 221, 239, 0.12)`.
   - Prefix: `Icons.search` (16px).
   - Suffix: Clear 'X' icon button when text is entered.
   - Real-time client-side search across document title, provider name, extracted test names, values, and prescription drugs.
5. **Timeline Document Feed:**
   - Grouped by month/year headers (e.g. *"JANUARY 2026"*, DM Mono, 9px, letter spacing 1.08).
   - Each item is rendered using `TimelineDocumentCard`:
     - **Date Column (42px):** Day number (16px Mono) + Month abbreviation (7.5px Mono).
     - **Glowing Timeline Connector (15px):** Continuous 1px vertical line (`rgba(111, 177, 255, 0.20)`) with a glowing electric blue dot (6x6 circle, box-shadow radius 10px `#6FB1FF`).
     - **Record Card:** Glass surface (`rgba(255, 255, 255, 0.035)`), border `rgba(202, 221, 239, 0.11)`, radius 18px.
       - Icon box (34x34) colored by doc type.
       - Title (Manrope 14px bold) + Provider and page count (12px muted).
       - Badges Row: Doc Type badge (`BadgeType.blue`), Values count (e.g. *"3 VALUES"*), Abnormal flags (e.g. *"▲ HBA1C 6.8"* or *"▼ VIT_D 14.2"*), and Review badge if flagged.
       - "EXTRACT FACTS" Action: Displayed if document has 0 extracted observations. Tapping triggers on-device OCR extraction immediately.
       - More Menu (`Icons.more_vert`): Options to "Extract Facts" or "Delete Document" (opens `MOD-03`).
6. **Empty State:**
   - Displayed if vault is empty or search returns 0 results.
   - Clean slate icon in glowing circle (`Icons.history_edu_outlined`).
   - Title: *"Your Health Timeline is Clean"*.
   - Subtitle: *"No records yet. Tap + to scan or upload your first report, or load sample records to test."*
   - Action Button: *"Load Sample Lab Reports"* (seeds 3 demo reports into SQLite vault).

---

## SCR-03: Longitudinal Comparison / Trends Screen

* **Component:** `TrendsScreen` (`lib/features/trends/presentation/trends_screen.dart`)
* **Route:** `/trends` (Shell Branch 2)
* **Parent:** `AppShell` (Header and Nav visible; FAB hidden).

### Visual Hierarchy & Layout (Top to Bottom)

1. **Header Area:**
   - Eyebrow: *"LONGITUDINAL COMPARISON"* (DM Mono, 9px).
   - Title: *"See what\n"* + *"changed."* (Manrope, 35px, italic blue `#89C6FF`).
   - Subtitle: *"Tests that appear in two or more reports, compared with on-device math."* (Manrope, 14px, color `#8CA0B1`).
2. **Biomarker Trends List:**
   - Rendered as a vertical list of `BiomarkerTrendChart` widgets.
   - **Compact View (Default):**
     - Container: `PaperCard` (background `#EDF3F8`, radius 24px, padding 17px).
     - Eyebrow: *"X REPORTS · JAN 25 – JAN 26"* (DM Mono, 9px, color `#60798D`).
     - Test Name (14px bold `#1F3447`) + Latest Value & Unit (24px bold `#1F3447`).
     - Sparkline on right (110x42 canvas sparkline with data points).
     - Foot Row: Delta text (*"vs previous: +0.6 % (+9.7% relative)"*) + Status Badge (`HIGH`, `LOW`, `NORMAL`).
     - Expand Arrow icon (`Icons.keyboard_arrow_down`).
   - **Expanded View (On Tap):**
     - Divider line (`rgba(31, 52, 71, 0.12)`).
     - Timeframe Tabs: `All`, `1Y`, `6M`, `3M`.
     - Tap prompt: *"TAP ANY POINT TO OPEN ITS SOURCE"*.
     - Full Interactive Chart: `fl_chart` LineChart (150px height) featuring reference range horizontal dashed guidelines, data dots, and tooltip overlays.
     - Metrics Comparison Grid (2 equal columns):
       - Column 1: *"LATEST VS PREVIOUS"* delta and relative percentage.
       - Column 2: *"EARLIEST VS LATEST"* overall delta and date range.
     - Non-SaMD Math Notice: *"Calculated on your phone from the values in your reports. Swaiva compares numbers; it doesn’t interpret what they mean for you."*
     - "READINGS · SOURCE CITED" List: Every individual observation with exact date, raw test name, page number, status badge, value, and unit. Tapping any reading opens `SCR-08 ProvenanceViewerScreen` with bounding box pre-highlighted.
3. **Single Observation Footer Notice:**
   - Text notice displaying tests with only 1 reading: *"X more tests have only one reading so far: CBC, URINE_PROTEIN... Add another report to unlock trends."*
4. **Empty State:**
   - Graph icon in glowing circle (`Icons.auto_graph_rounded`).
   - Title: *"Longitudinal Biomarker Trends"*.
   - Description explaining on-device math.
   - Action Button: *"Load Sample Lab Reports"*.

---

## SCR-04: Ask Your Health History (Q&A Mode)

* **Component:** `AskPrepScreen` (`lib/features/qa/presentation/ask_prep_screen.dart`)
* **Route:** `/ask-prep` (Shell Branch 3)
* **Parent:** `AppShell` (**Shell Header and Bottom Navigation are explicitly hidden** to dedicate full vertical viewport to conversation history and soft keyboard).

### Visual Hierarchy & Layout (Top to Bottom)

1. **Top Subview Header Bar:**
   - Left: Atomic `SwaivaLogo` (size 24) + Title *"Ask & Prep"* (Manrope, 16px bold).
   - Middle: Model Attribution Pill (e.g. `Icons.memory` + *"Deterministic Tool"* or *"Gemma 2B"* or *"Gemini Flash"*). Tapping opens `MOD-05 AI Model Selector`.
   - Right: Two action buttons:
     - Clear History Button (`Icons.delete_sweep_outlined`): clears active session messages.
     - Doctor Visit Prep Button (`Icons.assignment_outlined`): switches screen to `SCR-05 Doctor Visit Prep mode`.
2. **Chat Message Stream (Expanded):**
   - **Empty State (Zero Messages):**
     - Sparkle Icon: 48x48 box, gradient (`#27578E` to `#55497E`), `Icons.auto_awesome`.
     - Heading: *"Ask your health memory"* (Manrope, 20px, bold).
     - Subtitle: *"Ask any question about your labs, prescriptions, and timeline. Answers cite verbatim evidence from your records."*
     - Suggested Question Cards:
       1. *"How has my sugar changed across my last 3 reports?"*
       2. *"When did I start atorvastatin?"*
       3. *"Which results were outside the range?"*
       4. *"Prepare me for my next visit"* (Triggers `SCR-05`).
   - **User Message Bubble:**
     - Aligned right. Electric blue gradient container (`#2563EB` to `#1D4ED8`), rounded 18px (bottom-right 4px), white text (14px).
   - **Assistant Message Bubble:**
     - Aligned left. Dark slate container (`#131B25`), border `rgba(111, 177, 255, 0.20)`, rounded 18px (top-left 4px).
     - **Structured Fact Separation Sections:**
       1. *Model Attribution Badge:* Engine pill (e.g. "Deterministic DB Engine", "Gemma 2B LiteRT", or "Cloud Relay Gemini 2.5 Flash").
       2. *Formatted Response Text:* Markdown-rendered clinical explanation with highlighted numbers.
       3. *Lab Trend Card (if applicable):* Embedded `TrendInsightCard` showing delta and sparkline.
       4. *Calculation Details Card:* Deterministic math explanation box verifying deltas.
       5. *Source Citations Section:* Horizontal chip list of cited documents and page numbers. Tapping any chip opens `SCR-08 ProvenanceViewerScreen`.
       6. *Cloud AI Escalation Button:* Displayed for local responses: *"Review with Cloud AI (Zero-Retention Relay) ›"*. Tapping opens `MOD-02 Privacy Firewall Disclosure Modal`.
       7. *Medical Disclaimer Card:* Standard non-negotiable educational disclaimer box.
   - **Thinking Bubble:**
     - Displayed when `chatState.isThinking == true`. 3 animated glowing dots with microcopy *"Checking local vault & computing trends..."*.
3. **Bottom Prompt Bar (Docked):**
   - Quick Chips Row: Horizontal scrolling chips (*"Sugar across last 3 reports"*, *"Any abnormal tests?"*, *"When was my last lipid profile?"*).
   - Input Box: Glass container with text field (`hintText: "Ask about your health records…"`), multi-line capable, Enter-to-send support.
   - Send Button: 36x36 circular button (color `#B4D7FF`, icon `Icons.send_rounded`).
   - Zero-Egress Footnote: *"PRIVATE · 100% PROCESSED ON YOUR DEVICE"* (DM Mono, 7.5px, letter spacing 0.8).

---

## SCR-05: Doctor Visit Preparation Mode

* **Component:** `AskPrepScreen` with `_showingPrepScreen = true`
* **Access:** Triggered by asking visit prep questions in chat, tapping the suggested *"Prepare me for my next visit"* card, or tapping the visit brief icon in the top header.

### Visual Hierarchy & Layout (Top to Bottom)

1. **Top App Bar:**
   - Back Arrow Button (`Icons.arrow_back_rounded`): switches state back to `SCR-04 Chat view`.
   - Title: *"Prepare for doctor visit"* (Manrope, 16px bold).
   - Subtitle: *"Deterministic summary for your appointment"* (12px muted).
2. **Timeframe Selector Tabs:**
   - Row with 4 options: `3 Months`, `6 Months` (Default), `1 Year`, `All Time`.
   - Selecting a tab immediately recomputes the `VisitBriefData` for that window.
3. **Visit Brief Summary Card (`PaperCard`):**
   - Header: *"VISIT BRIEF OVERVIEW"* + *"Key Health Highlights"*.
   - **Section 1: Abnormal Biomarkers & Trends:**
     - List of all out-of-range lab tests in the selected timeframe.
     - Each item shows test name, latest reading, status badge (`HIGH` / `LOW`), and delta from previous test.
   - **Section 2: Active Prescriptions:**
     - List of medications prescribed within the timeframe (brand name, dosage, frequency).
   - **Section 3: Questions to Ask Your Doctor:**
     - 3 to 5 deterministically generated consultation questions tailored to the user's specific abnormal markers and active prescriptions.
4. **Action Buttons:**
   - **"Export 1-Page PDF Brief":** ElevatedButton (color `#B4D7FF`, text `#0B0E12`, icon `Icons.picture_as_pdf`). Generates an A4 PDF document using pure Dart and opens system print/share sheet.
   - **"Refine with Cloud AI":** OutlinedButton. Opens `MOD-02 Privacy Firewall Disclosure Modal` to get AI-synthesized consultation talking points.

---

## SCR-06: Privacy & Vault Center ("You") Screen

* **Component:** `PrivacyVaultCenterScreen` (`lib/features/privacy_firewall/presentation/privacy_vault_center_screen.dart`)
* **Route:** `/you` (Shell Branch 4) and `/privacy-vault` (Root Route)
* **Parent:** `AppShell` (Header and Nav visible; FAB hidden).

### Visual Hierarchy & Layout (Top to Bottom)

1. **Header Area:**
   - Eyebrow: *"YOUR SPACE · PRIVACY & VAULT"* (DM Mono, 9px).
   - Title: *"Private by\n"* + *"design."* (Manrope, 35px, italic blue `#89C6FF`).
2. **Privacy Core Visual:**
   - Large container (200px height, radius 28px) with radial electric glow (`rgba(111, 177, 255, 0.15)`).
   - Center Circular Badge (140x140, border `rgba(182, 162, 255, 0.20)`):
     - `Icons.lock_outline_rounded` (24px, color `#B4D7FF`).
     - *"100% On-Device Encrypted Vault"* (11px bold).
     - *"X Records · AES-256"* (8px Mono muted).
3. **Settings Group 1: Security Controls:**
   - Rounded card container (`#131B25`, radius 24px, padding 16px).
   - Row 1: *"On-device processing"* + subtitle *"Your health data stays local by default"* + static active toggle.
   - Row 2: *"Biometric App Lock"* + subtitle *"Fingerprint or PIN on launch and after 60s background"* + interactive custom toggle switch.
   - Row 3 (Conditional): *"Lock vault now"* (visible if biometric lock is enabled). Tapping immediately locks vault and activates `SCR-00`.
   - Row 4: *"Connected sources"* + subtitle *"X health record source(s) · Y files"* + navigation chevron › (navigates to `/timeline`).
   - Row 5: *"Your profile"* + subtitle *"Personal details and local preferences"*.
4. **Settings Group 2: On-Device AI Engine (Gemma 4 LiteRT):**
   - Dedicated card container (`#131B25`, radius 24px, border `rgba(111, 177, 255, 0.12)`).
   - Header: Microchip icon (`Icons.memory_rounded`, violet `#B6A2FF`) + Title *"Gemma 4 (2B) On-Device Model"*.
   - Subtitle: *"Optional 2.58 GB · Wi-Fi Recommended"* or *"Installed · LiteRT Runtime Ready"*.
   - Description: *"Enables rich on-device conversational reasoning and vision extraction offline. Swaiva continues to work completely offline with the zero-byte deterministic engine even if not downloaded."*
   - Status & Actions:
     - *Not Downloaded:* Violet FilledButton *"Download Gemma 4 (2.58 GB)"*.
     - *Downloading:* LinearProgressIndicator with percentage and MB downloaded + *"Cancel"* button.
     - *Installed:* Storage indicator (*"Storage: 2.58 GB occupied"*) + *"Delete Model"* outlined button.
5. **Settings Group 3: Audit, Export & Wipe:**
   - Card container (`#131B25`, radius 24px).
   - Row 1: *"Privacy & audit history"* + subtitle (e.g. *"X sent · Y cancelled"*) + chevron › (opens `SCR-07`).
   - Row 2: *"Export all data"* + subtitle *"swaiva_export.json + decrypted original documents"*. Tapping writes export package to device directory.
   - Row 3: *"Wipe vault"* (Destructive Red Styling `#FFB0A0`, icon `Icons.delete_outline`) + subtitle *"Permanently delete all records and encryption keys"*. Tapping opens `MOD-04`.
6. **Safety Disclaimer:** Centered text displaying `AppConstants.generalSafetyDisclaimer`.

---

## SCR-07: Privacy & Audit History Screen

* **Component:** `AuditHistoryScreen` (`lib/features/privacy_firewall/presentation/audit_history_screen.dart`)
* **Route:** `/audit-history` (Root Navigator)
* **Parent:** Standalone Scaffold with Back button in AppBar.

### Visual Hierarchy & Layout (Top to Bottom)

1. **Top App Bar:**
   - Title: *"Privacy & audit history"* (14px bold) + Subtitle *"Every Privacy Firewall decision, kept on this phone"* (12px muted).
2. **Shield Banner:**
   - Green-tinted container (`rgba(61, 154, 122, 0.12)`), radius 14px.
   - Icon: `Icons.shield_outlined` (color `#8FE0BD`).
   - Copy: *"Cloud AI only runs when you tap “Approve & Send Once”. Both approvals and cancellations are recorded here, on your phone."*
3. **Audit Log Feed:**
   - If empty: Container with message *"No disclosures yet. Everything so far has been processed on this phone."*
   - Log Cards: Glass container (`rgba(255, 255, 255, 0.035)`), radius 18px.
     - Top Row: Query Intent (e.g. *"Doctor Visit Preparation"* or *"Health Question"*) + Status Badge (`APPROVED_ONCE` in blue or `CANCELLED` in neutral).
     - Row 2: Timestamp (formatted `dd/MM/yyyy, hh:mm a`) + Destination Provider (*"Secure Google Cloud AI"*).
     - Row 3: Audit Hash (*"Audit Hash: 7a8f3b…"* SHA-256 fingerprint).
     - Collapsible Payload Details: `ExpansionTile` with title *"View what was sent"* / *"View what would have been sent"*. Expanding reveals a dark scrollable container displaying the sanitized payload formatted in readable plain English.

---

## SCR-08: Document Provenance Viewer Screen

* **Component:** `ProvenanceViewerScreen` (`lib/features/provenance_viewer/presentation/provenance_viewer_screen.dart`)
* **Route:** `/provenance-viewer` (Root Navigator)
* **Arguments:** `documentId`, `initialPage` (int), `highlightBbox` (List<double>), `testName` (String), `testValue` (String).

### Visual Hierarchy & Layout (Top to Bottom)

1. **Top App Bar:**
   - Leading: Close button ('X', `Icons.close_rounded`).
   - Title & Subtitle: Document Title + Provider, Date, and current Page number.
   - Trailing: Delete button (`Icons.delete_outline`, red tint). Opens delete confirmation modal.
2. **Page Switcher Bar:**
   - Horizontal pill selector with buttons for each page: `P1`, `P2`, `P3`... Active page highlighted in blue.
   - Zoom Toggle Button: Circular glass button (`Icons.zoom_in` / `Icons.zoom_out`).
3. **Interactive Document Canvas:**
   - `InteractiveViewer` with `TransformationController` enabling pinch-to-zoom and pan.
   - Renders decrypted document bitmap or synthesized high-contrast clinical report canvas.
   - **Bounding Box Highlight (`.pg-hl`):**
     - When an observation is selected, renders an animated, pulsing electric blue overlay rectangle positioned via normalized coordinates `[left, top, right, bottom]` ($0.0 \dots 1.0$).
     - Border: `2px solid #6FB1FF`, background: `rgba(111, 177, 255, 0.25)`, glowing shadow.
     - Attached Label: Pill tag displaying test name and value (e.g. *"HbA1c: 6.8 %"*).
4. **Bottom Citation Sheet / Facts Drawer:**
   - Expandable bottom drawer listing all clinical facts extracted from the active page.
   - Tapping any fact pans the document canvas directly to its bounding box coordinates.

---

## SCR-09: Human-in-the-Loop Review Screen

* **Component:** `ReviewScreen` (`lib/features/extraction/presentation/review_screen.dart`)
* **Route:** `/review-screen` (Root Navigator)
* **Arguments:** `observation` (`ObservationEntry`).

### Visual Hierarchy & Layout (Top to Bottom)

1. **Top App Bar:**
   - Leading: Close button ('X').
   - Title: *"Review extracted facts"*.
   - Subtitle: *"Flagged: value needs your verification"* (Amber `#D3A21C`) or *"Confidence: 96%"*.
2. **Shield Privacy Notice:**
   - Green-tinted banner: *"Read entirely on this phone. Every value is linked to the exact spot on the page it came from."*
3. **Warning Banner (Conditional):**
   - If confidence $< 0.85$, displays prominent amber box: *"Needs Human-in-the-Loop Review: The extracted number did not match OCR tokens with high confidence. Compare with your report and adjust if needed."*
4. **Editable Form Fields:**
   - Field 1: `TEST NAME (AUTO-DETECTED)` (Text input).
   - Field 2 & 3 (Two Columns): `VALUE` (Numeric text input) and `UNIT` (Text input).
   - Field 4: `REFERENCE RANGE` (Text input, e.g. "4.0 - 5.6").
5. **Extracted Provenance Card (`PaperCard`):**
   - Canonical Code and page number.
   - Status Badge (`HIGH`, `LOW`, `NORMAL`).
   - Confidence Progress Bar (horizontal meter colored amber or green).
6. **Bottom Dock Button:**
   - Primary full-width button: *"Save to vault"* (Color `#B4D7FF`, text `#0B0E12`, icon `Icons.check_circle_outline`).
   - Action: Updates SQLite observation with `is_user_verified = 1`, `confidence = 1.0`, updates numeric values, and pops back with success SnackBar.

---

## MOD-01 to MOD-07: Modals & Dialogs Specifications

### MOD-01: Add Record Bottom Sheet
* **Component:** `DocumentIngestionService.showAddRecordSheet`
* **Trigger:** Bottom Nav FAB or Home Import card.
* **Layout:**
  - Grabber bar (38x4px, rounded).
  - Title: *"Add a record"* (Manrope, 19px, bold).
  - Subtitle: *"Files are encrypted on this phone the moment they arrive, then read on-device. Nothing is uploaded."*
  - Option 1: *"Scan document"* (Camera icon in blue box, auto edge detection).
  - Option 2: *"Import PDF or image"* (File icon in violet box, multi-file FilePicker).
  - Option 3: *"Load Sample Lab Reports (Demo)"* (Book icon in green box, instant demo seeding).
  - Footer Chip: *"AES-256-GCM VAULT · WORKS OFFLINE"*.

### MOD-02: Privacy Firewall Disclosure Modal
* **Component:** `DisclosureModal`
* **Trigger:** Tapping "Review with Cloud AI" on any chat response or prep brief.
* **Layout:**
  - Non-dismissible blocking sheet (`isDismissible: false, enableDrag: false`).
  - Eyebrow: *"PRIVACY FIREWALL"* (DM Mono, 9px, violet `#D8CCFF`).
  - Title: *"Review before anything leaves your phone"*.
  - Subtitle: *"Nothing has been sent. This request goes out once, only if you approve it."*
  - Metadata Rows:
    - `SENDING TO`: *"Secure Google Cloud AI"*.
    - `PURPOSE`: *"Answering your health question"* or *"Doctor visit preparation"*.
    - `PERSONAL INFO REMOVED`: Chips for Patient Name, Phone, Hospital ID, Address & PIN.
    - `PRIVACY SCAN`: *"Passed · 0 personal details found"*.
    - `SERVER STORAGE`: *"None · Deleted immediately"*.
  - Payload Inspection Box: Dark code container showing plain English formatted text with option to toggle raw JSON.
  - Action Buttons:
    - Primary Button: *"Approve & Send Once"* (Electric blue gradient).
    - Secondary Button: *"Cancel"* (Dismisses without sending).

### MOD-03: Confirm Delete Document Sheet
* **Component:** `TimelineScreen._confirmDeleteDocument`
* **Trigger:** Document card popup menu or Provenance Viewer app bar.
* **Layout:**
  - Title: *"Delete this document?"*.
  - Warning Copy: *“Document Name” and its linked clinical facts will be permanently removed from the vault. Citations that point to it will disappear.*
  - Action Button: *"Delete Document"* (Red background `#33D9773F`, red border `#4DD9773F`, text `#FFB0A0`).
  - Cancel Button: *"Cancel"*.

### MOD-04: Wipe Vault Confirmation Sheet
* **Component:** `PrivacyVaultCenterScreen._confirmWipeVault`
* **Trigger:** "Wipe vault" row in Privacy Vault Center.
* **Layout:**
  - Title: *"Wipe the entire vault?"*.
  - Warning Copy: *This permanently deletes all documents, every extracted value, and the audit history from this phone. There is no cloud backup — export first if you want a copy.*
  - Action Button: *"Wipe vault"* (Red background `#33D9773F`, text `#FFB0A0`, icon `Icons.delete_forever`).
  - Cancel Button: *"Cancel"*.

### MOD-05: Local AI Model Selector Bottom Sheet
* **Component:** `AskPrepScreen._showAiModelSelector`
* **Trigger:** AI chip button in Ask & Prep top header.
* **Layout:**
  - Title: *"Local AI Inference Engine"*.
  - Radio Option 1: *"Deterministic Tool Engine"* (Zero-byte, exact SQL queries).
  - Radio Option 2: *"Gemma 4 (2B) LiteRT"* (Offline generative LLM; shows download progress if not installed).
  - Radio Option 3: *"Google Built-in AICore / Gemini Nano"* (Android system model).
  - Action: *"Custom URL"* button to configure local LAN or self-hosted weight downloads (opens `MOD-06`).

### MOD-06: Custom Model Download URL Dialog
* **Component:** `AskPrepScreen._showCustomUrlDialog`
* **Trigger:** AI Model Selector sheet.
* **Layout:**
  - Dialog title: *"Custom Model Download URL"*.
  - Explanation: *"Enter a direct download URL to a .litertlm model file (e.g. self-hosted server, local LAN, or signed URL):"*.
  - TextField with placeholder `https://...`.
  - Actions: *"Cancel"* and *"Start Download"*.

### MOD-07: Ingestion Progress Overlay
* **Component:** Inline banner on `HomeScreen` and `TimelineScreen`.
* **Layout:**
  - Electric blue container with `CircularProgressIndicator` (stroke width 2).
  - Dynamic status messages: *"Opening scanner…"* $\to$ *"Encrypting scans into private vault…"* $\to$ *"Extracting facts from scan X of Y…"*.
