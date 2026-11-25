---
title: Local retest and trend reminders
description: Nothing brings people back between lab visits. Add on-device notifications for overdue tests and worsening trends, with no health detail in the notification text.
status: open
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

## Problem

Reminders were left out of the 2-day build ("drop first" in the spec), so the app is only opened when a new report arrives. A health memory people like should notice what they would forget.

## Wanted

- **Overdue tests:** for tests the person has tracked at least twice, remind when the latest is older than a per-test interval (for example HbA1c 6 months, lipids 12 months, TSH 12 months; intervals in the dictionary, editable off by test).
- **Trends:** when a test moved further outside its printed range across the last 3 reports, offer to add it to the next visit brief. Trend maths stays in Dart (existing trends code).
- Scheduled on the phone only (`flutter_local_notifications` or WorkManager; pin exactly). No Firebase Messaging. `POST_NOTIFICATIONS` is already declared; ask at the moment the first reminder is turned on, not at launch.
- Notification text carries no values, names or test results: "You have a test that may be due. Open Swaiva to see it." The detail shows only inside the app (behind the app lock).
- A switch per reminder type in the Privacy Center, off until the person turns it on.

## Done when

- Unit tests for the due/trend rules on demo data with a fixed clock.
- A test checks that no notification payload contains a test value, test name or date.
- Decision recorded in `docs/DECISIONS.md`.
