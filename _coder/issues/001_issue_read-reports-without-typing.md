---
title: Read a real report without making people type it in
description: Importing a real lab report should end in a pre-filled review screen, not manual entry. Fix the no-consent path, widen the test dictionary and measure extraction on real report layouts.
status: wip
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

## Problem

The first import of a real report is what makes or breaks the app, and today it is the weakest step.

- **Everyday phones without `read_report` consent** get manual entry: every value is typed by hand (`ExtractionRouter.choose` → `ExtractionPath.manual`, D-020). Nothing on the phone tries to read the report first.
- **Flagship phones** use the prototype's regex extractor (`lib/core/ai/local_document_extractor.dart`). It saves first and asks for review afterwards, and its accuracy on real Indian lab layouts has never been measured.
- **The test dictionary has 67 tests** (`assets/data/biomarker_dictionary.json`, version 1.0.0). The core panels are there (most of CBC, LFT, KFT, lipids, thyroid, iron, vitamins), but common rows are missing: absolute counts, MPV/PDW, urine routine, folate, magnesium, bicarbonate, LDH, amylase/lipase, Lp(a), UACR, hormones. A row whose name is not in the dictionary cannot be matched, trended or asked about by name.

## Wanted

1. On every path that would show manual entry, run the on-device extractor first (no network) and pre-fill the draft review screen with its rows. The user checks and corrects instead of typing. D-020 already names this as "a small change in `ReportReadFlow`".
2. Fill the dictionary gaps above, with aliases as the big labs print them.
3. Measure extraction on a golden set of de-identified real report layouts (Lal PathLabs, Thyrocare, SRL, Metropolis, a hospital lab) in `test/benchmark/extraction_golden_benchmark_test.dart`, reporting recall and value accuracy per layout.

## Done when

- Importing a report on an everyday phone with `read_report` off shows pre-filled rows in `DraftReviewScreen`; nothing is saved until Save; no network call is made.
- The dictionary covers the panels above, and a test checks that every code is unique and every alias resolves to one code.
- The benchmark reports per-layout recall and value accuracy, and its numbers are recorded in a report under `_coder/reports/`.
- Privacy invariants hold: PII scrub before FTS indexing, abnormal flags computed in Dart, `flutter analyze` and `flutter test` clean.
