---
title: A guided first run that ends with an answer, and sample data that can be removed
description: New users land on an empty timeline, and sample data can only be removed by wiping the whole vault. Guide the first import through to a first cited answer.
status: open
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

## Problem

- Onboarding ends with `context.go('/timeline')` (`lib/features/onboarding/presentation/onboarding_screen.dart`). With no reports, the user sees an empty list and has to find import on their own.
- "Load sample data" (onboarding and the timeline's empty state) mixes fictional reports into the real ones. There is no flag that marks them, so the only way to remove them is "Wipe the entire vault", which also deletes the user's own reports.
- Home's empty state talks about features instead of the next step.

## Wanted

- Tag sample records (a column or a settings list of seeded document ids, added in a new migration step) and offer "Remove sample data" in the Privacy Center and as a banner on Timeline/Home while sample data exists. Removing it deletes only sample documents, their observations, FTS rows and vault files.
- A short first-run path after onboarding: import your first report → check the values → ask one suggested question about it → see the cited answer. Each step is skippable; progress is stored in `app_settings`.
- Empty states on Home, Timeline, Trends and Ask point to the one next action.

## Done when

- Widget tests: sample data load and remove leaves user-imported reports untouched; the first-run checklist advances on import, save and first answer.
- Copy follows the 11px text floor and the `SwaivaColors` rules (architecture and contrast tests stay green).
