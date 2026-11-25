---
title: Clear what stops real people using it with real reports
description: The fictional-data banner, debug release signing, the 1.0.0+1 version and the missing Play Data safety answers block any real use.
status: open
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

## Problem

- `kFictionalDataOnly = true` (`lib/features/privacy_center/presentation/cloud_privacy_section.dart`) stays on until the Gemini data-use terms are decided (BUILD_PLAN O2). On the unpaid Developer API tier Google may use prompts to improve its products.
- Release builds are signed with the debug key (`android/app/build.gradle.kts`, `signingConfig = signingConfigs.getByName("debug")`).
- `pubspec.yaml` version is still `1.0.0+1`.
- The Play Console Data safety form and privacy policy have not been written from the code (Firebase anonymous Auth, Firestore value-free alerts, Messaging, Gemini calls with consent).
- Docs are stale: the PRD (`swaiva_phase_1_prd_agentic_source_of_truth.md`) still describes a Kotlin build without family features, and `docs/STATUS_REPORT.md` still says 353 tests and predates pairing and the new theme.

## Wanted

1. **Owner decision:** paid Gemini tier or Vertex AI via AI Logic. Then flip `kFictionalDataOnly`, record the decision in `docs/DECISIONS.md`.
2. Release keystore read from `android/key.properties` (git-ignored), with a fallback to debug signing only for local builds and a loud warning.
3. Versioning rule (for example `0.9.0+N` for the first testers).
4. Data safety answers and a short privacy policy page derived from the code.
5. Mark the PRD as superseded by the spec and `CLAUDE.md`, and refresh the status report.

## Done when

- A release APK signed with the release key installs over a previous tester build.
- `kFictionalDataOnly` is false only after item 1 is recorded.
