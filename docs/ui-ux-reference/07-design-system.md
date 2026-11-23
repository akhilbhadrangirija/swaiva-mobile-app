# 07. Design System

This document extracts and defines the complete design system of Swaiva, titled **Cosmic Slate**, matching the standalone HTML reference (`swaiva-mobile.html`) and the Flutter implementation in `lib/app/theme/`.

---

## 1. Color Palette Tokens

The Swaiva design system utilizes a dark cosmic slate foundation paired with high-contrast clinical paper surfaces and glowing electric accents.

```
+-----------------------------------------------------------------------------------+
|  Cosmic Slate Dark Foundation                                                     |
|  #0B0E12 (Ink)     #070A0E (Deep)    #131B25 (Soft)    rgba(255,255,255,0.035)    |
+-----------------------------------------------------------------------------------+
|  High-Contrast Clinical Paper Surfaces                                            |
|  #EDF3F8 (Paper)   #1F3447 (Strong)  #526A7E (Body)    #155E9F (Accent)           |
+-----------------------------------------------------------------------------------+
|  Primary Brand & Electric Accents                                                 |
|  #B4D7FF (Blue)    #6FB1FF (Electric) #B6A2FF (Violet) #89C6FF (Sky)              |
+-----------------------------------------------------------------------------------+
|  Clinical Status & Reference Range Tokens                                         |
|  #D9773F (High)    #8B7CF0 (Low)     #D3A21C (Review)  #3D9A7A (OK)               |
+-----------------------------------------------------------------------------------+
```

### Color Token Table

| Token Name | Hex / RGBA Code | CSS Variable | Flutter Constant | Semantic Role |
|---|---|---|---|---|
| **Ink** | `#0B0E12` | `--ink` | `AppColors.ink` | Primary application background |
| **Deep** | `#070A0E` | `--deep` | `AppColors.deep` | Deep gradient background and dark code containers |
| **Soft** | `#131B25` | `--soft` | `AppColors.soft` | Secondary dark surface (settings groups, chat bubbles) |
| **Paper** | `#EDF3F8` | `--paper` | `AppColors.paper` | High-contrast light paper surface for clinical cards |
| **Paper Strong** | `#1F3447` | `--paper-strong` | `AppColors.paperStrong` | Dark contrast text and active pills on paper cards |
| **Paper Body** | `#526A7E` | `--paper-body` | `AppColors.paperBody` | Secondary body text and labels on paper cards |
| **Bright** | `#DCE7EF` | `--bright` | `AppColors.bright` | Primary light text on dark backgrounds |
| **Muted** | `#708596` | `--muted` | `AppColors.muted` | Secondary muted text, icons, and timestamps |
| **Soft Text** | `#9DB5C8` | `--soft-text` | `AppColors.softText` | Soft slate text for descriptions and subtitles |
| **Blue** | `#B4D7FF` | `--blue` | `AppColors.blue` | Primary pastel blue brand accent, buttons, and logos |
| **Electric** | `#6FB1FF` | `--electric` | `AppColors.electric` | Glowing electric blue accent, focused borders, highlights |
| **Violet** | `#B6A2FF` | `--violet` | `AppColors.violet` | Prescription pill icon tints, AI model badges |
| **Accent** | `#155E9F` | `--accent` | `AppColors.accent` | Deep blue link, arrow icons, and text on paper cards |
| **High** | `#D9773F` | `--high` | `AppColors.high` | Out-of-range high biomarker flag (▲), danger text |
| **Low** | `#8B7CF0` | `--low` | `AppColors.low` | Out-of-range low biomarker flag (▼) |
| **Review** | `#D3A21C` | `--review` | `AppColors.review` | Low-confidence extraction amber badge and warning |
| **OK / Normal** | `#3D9A7A` | `--ok` | `AppColors.ok` | Normal within-range biomarker green, security checks |
| **Border Light** | `rgba(202, 221, 239, 0.13)` | — | `AppColors.borderLight` | Thin divider lines and glass button borders |
| **Border Card** | `rgba(202, 221, 239, 0.11)` | — | `AppColors.borderCard` | Outline border around dark glass cards |
| **Border Electric**| `rgba(111, 177, 255, 0.20)` | — | `AppColors.borderElectric` | Glowing accent border for focused/active states |
| **Surface Glass** | `rgba(255, 255, 255, 0.035)`| — | `AppColors.surfaceGlass` | Translucent glass container fill |

---

## 2. Typography Hierarchy

Swaiva enforces a dual-font typographic system:
1. **Manrope:** Modern geometric sans-serif used for all UI text, headings, body copy, and button labels.
2. **DM Mono:** Monospaced typeface used for clinical codes, laboratory numbers, dates, timestamps, and uppercase eyebrows.

### Typographic Scale

| Style Name | Font Family | Size | Weight | Line Height | Tracking | Flutter Style |
|---|---|---|---|---|---|---|
| **H1 Display** | Manrope | 35px | 500 (Medium) | 1.04 | -2.1px (-0.06em) | `AppTypography.h1` |
| **H2 Section** | Manrope | 20px | 600 (SemiBold) | 1.20 | -0.9px (-0.045em)| `AppTypography.h2` |
| **Metric Large**| Manrope | 27px | 700 (Bold) | 1.00 | -1.35px (-0.05em)| `AppTypography.metricLarge` |
| **Metric Unit** | Manrope | 9px | 500 (Medium) | 1.00 | 0.0px | `AppTypography.metricUnit` |
| **Eyebrow** | DM Mono | 9px | 500 (Medium) | 1.00 | +1.08px (+0.12em)| `AppTypography.eyebrow` |
| **Eyebrow Dark**| DM Mono | 9px | 500 (Medium) | 1.00 | +1.08px (+0.12em)| `AppTypography.eyebrowDark` |
| **Body Large** | Manrope | 16px | 400 (Regular) | 1.50 | -0.16px (-0.01em)| `AppTypography.bodyLarge` |
| **Body Medium**| Manrope | 14px | 400 (Regular) | 1.43 | 0.0px | `AppTypography.bodyMedium` |
| **Body Small** | Manrope | 12px | 400 (Regular) | 1.33 | +0.12px (+0.01em)| `AppTypography.bodySmall` |
| **Label Small**| DM Mono | 10px | 600 (SemiBold) | 1.00 | +0.8px (+0.08em) | `AppTypography.darkTextTheme.labelSmall` |

---

## 3. Spatial System, Radii, and Elevation

### Spacing Scale
* `4px` / `6px`: Micro gap between icons and badge text; tag spacing.
* `8px` / `10px`: Standard gap between related items in rows; vertical card margin.
* `12px` / `14px`: Section padding; search bar internal padding; horizontal chip spacing.
* `16px` / `18px`: Screen edge padding; modal horizontal padding; card padding.
* `20px` / `24px`: Large card padding; header horizontal padding.
* `110px`: Dedicated bottom scroll padding on all shell screens to ensure floating navigation bar does not overlay content.

### Border Radius Hierarchy
| Radius | Components Applied |
|---|---|
| **30px** | Hero Card on Home (`_buildHeroCard`) |
| **28px** | High-contrast `PaperCard` (Story card, Trend cards, Overview card), Bottom modal sheets (`DisclosureModal`, `AddRecordSheet`) |
| **24px** | Floating Bottom Navigation Bar, Settings grouped cards (`PrivacyVaultCenterScreen`) |
| **22px** | Import Card with dashed border (`_buildImportCard`) |
| **20px** | Ask History Teaser Card, Empty state cards |
| **18px** | `TimelineDocumentCard`, User & Assistant chat bubbles |
| **16px** | Search bar, Input text fields, Dialogs |
| **14px** | Primary buttons, Filter pills, Metric grid items |
| **12px** | Small icon boxes, Multi-page switcher pills (`P1`, `P2`) |
| **7px** | `SwaivaBadge` clinical tags |
| **50% / Circle** | `SwaivaIconButton` (39x39), FAB (54x54), Status indicators |

### Glow Shadows & Lighting
* **FAB Glow:** Double layered box-shadow:
  - Ambient: `BoxShadow(color: rgba(0, 0, 0, 0.45), blurRadius: 30, offset: Offset(0, 12))`
  - Electric Bloom: `BoxShadow(color: rgba(111, 177, 255, 0.30), blurRadius: 24, spreadRadius: 1)`
* **Floating Navbar Shadow:**
  - Ambient: `BoxShadow(color: rgba(0, 0, 0, 0.40), blurRadius: 30, offset: Offset(0, 12))`
* **Timeline Glowing Node:**
  - `BoxShadow(color: #6FB1FF, blurRadius: 10, spreadRadius: 1)`
* **Provenance Bounding Box Glow:**
  - `BoxShadow(color: rgba(111, 177, 255, 0.40), blurRadius: 12, spreadRadius: 2)`
