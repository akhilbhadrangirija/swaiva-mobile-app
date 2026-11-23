# 02. Screen Inventory

This document provides a complete, structured catalog of every distinct visual screen, view mode, modal bottom sheet, and alert dialog present in the Swaiva application.

---

## 1. Screen Registry Table

| Screen ID | Screen Name | Route / Path | Navigation Container | Feature Module | Access Method | Auth Required |
|---|---|---|---|---|---|---|
| **SCR-00** | Biometric Vault Lock Screen | Overlay (No Route) | `AppLockGuard` Stack | Security / Privacy Firewall | Cold start or after 60s background | Hardware Biometric / PIN |
| **SCR-01** | Home / Health Overview | `/home` | Shell Branch 0 | Home / Dashboard | Tap "Home" in Bottom Nav or tap Swaiva Brand Logo | Vault Unlocked |
| **SCR-02** | Connected History / Timeline | `/timeline` | Shell Branch 1 (Initial Route) | Timeline / Memory | Default landing screen or tap "Timeline" in Bottom Nav | Vault Unlocked |
| **SCR-03** | Longitudinal Comparison / Trends | `/trends` | Shell Branch 2 | Trends / Analytics | Tap "Trends" in Bottom Nav, tap trend chart on Home, or tap ↗ arrow | Vault Unlocked |
| **SCR-04** | Ask Your Health History (Q&A Mode) | `/ask-prep` | Shell Branch 3 | Cited Health Q&A | Tap "Ask & Prep" in Bottom Nav or tap "Ask your health history" card on Home | Vault Unlocked |
| **SCR-05** | Doctor Visit Preparation Mode | `/ask-prep` (State Subview) | Shell Branch 3 | Appointment Prep | Tap "Prepare me for my next visit" suggestion or type "prepare"/"doctor visit" in chat | Vault Unlocked |
| **SCR-06** | Privacy & Vault Center ("You") | `/you` or `/privacy-vault` | Shell Branch 4 / Root Route | Privacy & Vault Center | Tap "You" in Bottom Nav or tap Shield icon in Top Header | Vault Unlocked |
| **SCR-07** | Privacy & Audit History | `/audit-history` | Root Navigator (`context.push`) | Privacy Firewall | Tap "Privacy & audit history" row in Privacy Vault Center | Vault Unlocked |
| **SCR-08** | Document Provenance Viewer | `/provenance-viewer` | Root Navigator (`context.push`) | Provenance Viewer | Tap any document card in Timeline, tap recent doc on Home, or tap source citation chip | Vault Unlocked |
| **SCR-09** | Human-in-the-Loop Review Screen | `/review-screen` | Root Navigator (`context.push`) | Extraction / HITL | Tap any low-confidence (`< 0.85`) observation badge on Timeline | Vault Unlocked |

---

## 2. Modal Sheets & Dialogs Registry

| Modal ID | Component Name | Source File | Trigger Location | Purpose | Dismissal Behavior |
|---|---|---|---|---|---|
| **MOD-01** | Add Record Bottom Sheet | `DocumentIngestionService.showAddRecordSheet` | Shell FAB or Home Import card | Present ingestion choices: Camera Scan, File Picker, or Load Demo Reports | Tap outside, swipe down, or select option |
| **MOD-02** | Privacy Firewall Disclosure Modal | `DisclosureModal` | Ask & Prep cloud escalation button | Zero-trust review of scrubbed payload before sending to Google Cloud Run Relay | Non-dismissible without explicit "Approve & Send Once" or "Cancel" tap |
| **MOD-03** | Confirm Delete Document Sheet | `TimelineScreen._confirmDeleteDocument` | Timeline card popup menu ("Delete") or Provenance Viewer app bar trash icon | Permanent deletion warning for encrypted file, observations, and citations | Tap "Cancel", tap outside, or tap red "Delete Document" |
| **MOD-04** | Wipe Vault Confirmation Sheet | `PrivacyVaultCenterScreen._confirmWipeVault` | Privacy Vault Center "Wipe vault" row | Cryptographic erase warning: deletes all files, encryption keys, and SQLite data | Tap "Cancel", tap outside, or tap red "Wipe vault" |
| **MOD-05** | Local AI Model Selector Sheet | `AskPrepScreen._showAiModelSelector` | Top app bar AI icon in Ask & Prep | Switch between Gemma 2B LiteRT, Google Built-in AICore, or manage local weights | Tap drag grabber or tap outside |
| **MOD-06** | Custom Model Download URL Dialog | `AskPrepScreen._showCustomUrlDialog` | AI Model Selector modal ("Custom URL") | Input direct HTTP/HTTPS URL to download `.litertlm` model weights | Tap "Cancel" or "Start Download" |
| **MOD-07** | Ingestion & Extraction Progress Banner | `HomeScreen` & `TimelineScreen` state | Triggering document scan or file import | Non-blocking inline banner with spinner showing current OCR extraction stage | Automatically dismissed upon ingestion completion |

---

## 3. Screen Relationships & Flow Taxonomy

```mermaid
graph TD
    SCR00[SCR-00 LockScreen] -->|Biometric Verified| SCR02[SCR-02 TimelineScreen]
    
    subgraph BottomNavTabs [Bottom Navigation Shell]
        SCR01[SCR-01 HomeScreen]
        SCR02[SCR-02 TimelineScreen]
        SCR03[SCR-03 TrendsScreen]
        SCR04[SCR-04 AskPrepScreen Q&A]
        SCR06[SCR-06 PrivacyVaultCenterScreen]
    end

    SCR01 <-->|Bottom Nav| SCR02
    SCR01 <-->|Bottom Nav| SCR03
    SCR01 <-->|Bottom Nav| SCR04
    SCR01 <-->|Bottom Nav| SCR06
    SCR02 <-->|Bottom Nav| SCR03
    SCR02 <-->|Bottom Nav| SCR04
    SCR02 <-->|Bottom Nav| SCR06
    SCR03 <-->|Bottom Nav| SCR04
    SCR03 <-->|Bottom Nav| SCR06
    SCR04 <-->|Bottom Nav| SCR06

    SCR01 -->|Add Report| MOD01[MOD-01 Add Record Sheet]
    SCR02 -->|FAB Tap| MOD01
    
    SCR01 -->|Tap Story / ↗| SCR03
    SCR01 -->|Tap Ask Card| SCR04
    SCR01 -->|Tap Recent Doc| SCR08[SCR-08 ProvenanceViewerScreen]

    SCR02 -->|Tap Doc Card| SCR08
    SCR02 -->|Tap Low Conf Obs| SCR09[SCR-09 ReviewScreen]
    SCR02 -->|Delete Doc| MOD03[MOD-03 Confirm Delete Sheet]
    
    SCR03 -->|Tap Point / Reading| SCR08

    SCR04 -->|Type 'prepare' / Tap Suggestion| SCR05[SCR-05 Doctor Visit Prep]
    SCR04 -->|Escalate to Cloud| MOD02[MOD-02 Privacy Firewall Modal]
    SCR04 -->|AI Model Icon| MOD05[MOD-05 AI Model Selector]
    MOD05 -->|Custom URL| MOD06[MOD-06 Custom URL Dialog]
    SCR04 -->|Tap Citation Chip| SCR08

    SCR06 -->|Audit History Row| SCR07[SCR-07 AuditHistoryScreen]
    SCR06 -->|Wipe Vault Row| MOD04[MOD-04 Wipe Vault Sheet]
    SCR06 -->|Connected Sources Row| SCR02
```
