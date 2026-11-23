# 04. UI Component Inventory

This document catalogs every reusable UI component across the Swaiva application, providing detailed property tables, styling definitions, visual variants, states, and usage locations.

---

## 1. Atomic & Shared Widgets (`lib/shared/widgets/`)

### 1.1 `SwaivaLogo`
* **File:** [swaiva_logo.dart](file:///Users/akhilbg/Code/swaiva-app/lib/shared/widgets/swaiva_logo.dart)
* **Purpose:** Renders the vector Swaiva atomic/orbital brand logo consisting of three intersecting ellipses rotated at $0^\circ, 60^\circ, 120^\circ$.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `size` | `double` | `32.0` | Outer width and height of the bounding square |
  | `color` | `Color?` | `AppColors.blue` (`#B4D7FF`) | Stroke color of the ellipses |
  | `strokeWidth` | `double` | `1.35` | Normalized stroke width scaled proportionally with size |
* **Variants & Usages:**
  - 32x32 in `AppShell` header brand button.
  - 46x46 in `LockScreen` hero orbital lock badge.
  - 30x30 inside `HomeScreen` planetary hero graphic core.
  - 24x24 in `AskPrepScreen` top navigation bar.

---

### 1.2 `SwaivaBadge`
* **File:** [swaiva_badge.dart](file:///Users/akhilbg/Code/swaiva-app/lib/shared/widgets/swaiva_badge.dart)
* **Purpose:** Clinical status and categorization tag matching `.badge` from the HTML reference: `font: 500 7.5px "DM Mono", letter-spacing: 0.04em, border-radius: 7px, padding: 3px 6px`.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `text` | `String` | Required | Uppercase text label displayed inside the badge |
  | `type` | `BadgeType` | `BadgeType.neutral` | Color and semantic styling variant |
  | `icon` | `Widget?` | `null` | Optional leading micro-icon (e.g. arrow, dot) |
* **BadgeType Variants:**
  | Variant | Text Color | Background Color | Semantic Meaning |
  |---|---|---|---|
  | `BadgeType.high` | `#D9773F` (High Orange) | `rgba(217, 119, 63, 0.15)` | Lab result above clinical reference range (▲) |
  | `BadgeType.low` | `#8B7CF0` (Low Violet) | `rgba(139, 124, 240, 0.16)` | Lab result below clinical reference range (▼) |
  | `BadgeType.review` | `#D3A21C` (Amber) | `rgba(211, 162, 28, 0.16)` | Low-confidence extraction requiring user review |
  | `BadgeType.normal` / `ok` | `#3D9A7A` (OK Green) | `rgba(61, 154, 122, 0.14)` | Biomarker within normal reference range |
  | `BadgeType.blue` | `#155E9F` / `#6FB1FF` | `rgba(111, 177, 255, 0.18)` | Document type (LAB REPORT) or Approved audit status |
  | `BadgeType.neutral` | `#8CA0B1` (Slate) | `rgba(140, 160, 177, 0.12)` | Value counts ("3 VALUES") or cancelled audit status |
* **Usages:** `HomeScreen`, `TimelineScreen`, `TimelineDocumentCard`, `BiomarkerTrendChart`, `AuditHistoryScreen`, `ReviewScreen`.

---

### 1.3 `SwaivaIconButton`
* **File:** [swaiva_icon_button.dart](file:///Users/akhilbg/Code/swaiva-app/lib/shared/widgets/swaiva_icon_button.dart)
* **Purpose:** Circular frosted glass action button matching `.icon-button` from the HTML reference: 39x39px, circular border `rgba(202, 221, 239, 0.13)`, glass surface `rgba(255, 255, 255, 0.035)`.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `icon` | `Widget` | Required | Centered icon (default size 18, color `#BFD3E3`) |
  | `onPressed` | `VoidCallback?` | `null` | Tap event handler. If null, renders non-clickable |
  | `tooltip` | `String?` | `null` | Accessibility and desktop hover tooltip |
  | `size` | `double` | `39.0` | Diameter of the circular button |
* **States:** Default (glass fill), Pressed (transparent ripple ink), Disabled (opaque/unclickable).
* **Usages:** Header Shield & Notification buttons, Provenance Viewer close & delete buttons, Review Screen close button.

---

### 1.4 `PaperCard`
* **File:** [paper_card.dart](file:///Users/akhilbg/Code/swaiva-app/lib/shared/widgets/paper_card.dart)
* **Purpose:** Clean, high-contrast light card container matching `.paper` in the HTML reference. Provides maximum contrast for medical charts, sparklines, and laboratory figures.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `child` | `Widget` | Required | Content widget tree |
  | `padding` | `EdgeInsetsGeometry?` | `EdgeInsets.all(19)` | Inner content padding |
  | `margin` | `EdgeInsetsGeometry?` | `EdgeInsets.only(top: 10)` | Outer spacing |
  | `borderRadius` | `double` | `28.0` | Corner curvature |
  | `onTap` | `VoidCallback?` | `null` | If provided, wraps card in `GestureDetector` |
* **Colors:** Background `#EDF3F8`, dark contrast text `#1F3447`, muted text `#526A7E`.
* **Usages:** `HomeScreen` (Story & Timeline cards), `BiomarkerTrendChart` (Trends screen cards), `ReviewScreen` (provenance box).

---

### 1.5 `SparklineChart`
* **File:** [sparkline_chart.dart](file:///Users/akhilbg/Code/swaiva-app/lib/shared/widgets/sparkline_chart.dart)
* **Purpose:** Canvas-drawn lightweight sparkline chart calculating exact cubic bezier curves between sequential numerical points.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `values` | `List<double>` | Required | Ordered numeric values to plot |
  | `width` | `double` | `118.0` | Canvas width |
  | `height` | `double` | `44.0` | Canvas height |
  | `lineColor` | `Color` | `#3479B9` | Stroke color of the spline |
  | `dotColor` | `Color` | `#EDF3F8` | Inner fill color of the endpoint dots |
  | `showDots` | `bool` | `true` | Whether to draw circular endpoint markers |
  | `showGradientFill` | `bool` | `false` | Whether to render vertical fading gradient fill beneath curve |
* **Edge Cases:** Handles empty lists (returns `SizedBox`), 1 item (renders single centered dot), identical min/max (pads range by 1.0).
* **Usages:** `HomeScreen` story card, `BiomarkerTrendChart` compact card, `TrendInsightCard` in chat.

---

### 1.6 `DashedRRectPainter`
* **File:** [dashed_rrect_painter.dart](file:///Users/akhilbg/Code/swaiva-app/lib/shared/widgets/dashed_rrect_painter.dart)
* **Purpose:** Custom painter drawing dashed borders around rounded rectangles.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `color` | `Color` | `#B4D7FF` | Border stroke color |
  | `strokeWidth` | `double` | `1.2` | Thickness of the dashed line |
  | `dashWidth` | `double` | `6.0` | Length of each solid dash segment |
  | `dashSpace` | `double` | `4.0` | Distance between dash segments |
  | `borderRadius` | `double` | `22.0` | Corner radius of the rounded rectangle |
* **Usages:** `HomeScreen` import card ("Add a report").

---

## 2. Domain & Feature Components

### 2.1 `TimelineDocumentCard`
* **File:** [timeline_document_card.dart](file:///Users/akhilbg/Code/swaiva-app/lib/features/timeline/presentation/widgets/timeline_document_card.dart)
* **Purpose:** Represents an ingested health record on the timeline with connected glowing vertical line and date column.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `document` | `DocumentEntry` | Required | Document metadata entity |
  | `observations` | `List<ObservationEntry>` | `[]` | Extracted facts linked to this document |
  | `onTap` | `VoidCallback?` | `null` | Tapping card (navigates to provenance viewer) |
  | `onObservationTap` | `Function(ObservationEntry)?` | `null` | Tapping abnormal observation badge |
  | `onExtractTap` | `VoidCallback?` | `null` | Tapping "EXTRACT FACTS" button |
  | `onDeleteTap` | `VoidCallback?` | `null` | Tapping popup menu delete |
  | `isLastInGroup` | `bool` | `false` | Adjusts timeline vertical line termination |
* **Visual Structure:**
  - Date Column: 42px width, Day (16px) + Month (7.5px).
  - Timeline Node: 15px width, 1px line + 6x6px glowing dot (`#6FB1FF`).
  - Card Box: Rounded 18px glass, icon box, title, provider/page count, badge row, popup menu.

---

### 2.2 `BiomarkerTrendChart`
* **File:** [biomarker_trend_chart.dart](file:///Users/akhilbg/Code/swaiva-app/lib/features/trends/presentation/widgets/biomarker_trend_chart.dart)
* **Purpose:** Interactive longitudinal trend card for biomarkers appearing in $\ge 2$ reports.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `summary` | `BiomarkerTrendSummary` | Required | Computed longitudinal metrics, points, and deltas |
  | `onPointTap` | `Function(ObservationEntry)?` | `null` | Tapping an individual reading to view source |
* **States:**
  - Compact: Shows summary stats, delta text, status badge, and small sparkline.
  - Expanded: Reveals timeframe tabs (`All`, `1Y`, `6M`, `3M`), 150px `fl_chart` LineChart with dashed reference bands, 2-column metrics comparison grid, and source-cited reading list.

---

### 2.3 `DisclosureModal`
* **File:** [disclosure_modal.dart](file:///Users/akhilbg/Code/swaiva-app/lib/features/privacy_firewall/presentation/widgets/disclosure_modal.dart)
* **Purpose:** Blocking, zero-trust Privacy Firewall modal presented before any request leaves the phone for Google Cloud Run Relay.
* **Properties:**
  | Property | Type | Default | Description |
  |---|---|---|---|
  | `intent` | `String` | Required | Operation intent (e.g. `COMPLEX_QA`, `VISIT_BRIEF`) |
  | `payload` | `SanitizedPayload?` | `null` | Sanitized payload object containing scrubbed data |
  | `redactedFields` | `List<String>` | `['Name', 'Phone', 'UHID', 'Hospital']` | List of scrubbed identifier chips |
  | `destinationProvider` | `String` | `'Google Cloud Run Relay → Gemini Flash'` | Server destination |
  | `onApprove` | `VoidCallback?` | `null` | Handler when user approves request |
  | `onCancel` | `VoidCallback?` | `null` | Handler when user rejects request |
* **Interactions:**
  - "View raw technical data" / "Show readable text" toggle switch.
  - "Approve & Send Once" button $\to$ logs `APPROVED_ONCE` in SQLite and proceeds.
  - "Cancel" button $\to$ logs `CANCELLED` in SQLite and dismisses.

---

### 2.4 Chat Response Widgets (`lib/features/qa/presentation/widgets/`)

| Widget Name | Purpose | Key Content |
|---|---|---|
| `ModelAttributionBadge` | Displays the inference engine powering the response | Pill with engine name (`Deterministic DB Tool`, `Gemma 2B LiteRT`, `Gemini 2.5 Flash`) |
| `FormattedChatResponse` | Renders conversational response with highlighted numbers | Markdown parser, bold numbers, sanitized punctuation |
| `TrendInsightCard` | Embedded visual trend inside chat bubble | Test name, delta pill, and mini sparkline |
| `CalculationDetailsCard` | Shows deterministic on-device math verification | Formula explanation, old value vs new value, absolute delta |
| `SourceCitationSection` | Horizontal scrolling pills of source documents | Document title, page number, and bounding box link |
| `MedicalDisclaimerCard` | Mandatory non-SaMD educational disclaimer | Standard disclaimer text with info icon |
| `LabTrendSection` | Section grouping multiple lab test changes in chat | Stacked list of lab trends with color-coded deltas |
