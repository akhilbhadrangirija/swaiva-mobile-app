---
title: Extractor bugs found by the draft-quality benchmark
description: Micro-gram units read as g/dL, thousands commas, digits in test names and column-order tables. All affect both the flagship path and the pre-filled rows on everyday phones.
status: closed
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

Found by `test/benchmark/draft_quality_benchmark_test.dart`; numbers in [report 001](../reports/001_report_draft-quality-baseline.md). All in `lib/core/ai/local_document_extractor.dart`, so they reach both the flagship extract-and-save flow and the rows pre-filled on everyday phones (D-042).

1. **`g/dL` matched inside `µg/dL`** (most serious: a factor of 10⁶). The unit regex (copied four times in the file) has no `µg/dL`, `mcg/dL`, `ng/dL`, `mIU/mL`, `nmol/L`, `µmol/L`, `mg/L`, `mg/g`. `standardizeUnit` should also map `µ`/`u`/`mcg` spellings to `μ`. `OnDeviceDrafts`' printed-unit check passes it today because `g/dl` is a substring of `µg/dl`: check on unit boundaries instead.
2. **Thousands commas:** "7,800" → 7; Indian grouping "2,50,000" too. The value pattern needs `\d{1,3}(?:,\d{2,3})+(?:\.\d+)?` before `\d+(?:\.\d+)?`.
3. **A digit in the test name** ("Free T4", "T3", "Vitamin B12", "HbA1c") counts as "this line has a number", so a value on the next line is not joined. Check for a number after the matched name, in all three places (row, line, text line).
4. **Tables read column by column** give no rows on the text path. Pairing name, value, unit and range columns is possible when the counts match; decide after real fixtures show how often the layout pass misses.

## Done when

- Each fix has a synthetic fixture or a unit test, and the benchmark floors are raised to the new numbers.
- The flagship path's change is recorded in `docs/DECISIONS.md` (spec: on-device extraction stays as it is, so bug fixes only, no new behaviour).

## Resolution (25 Nov 2026)

Fixed as D-045; details and numbers in `docs/DECISIONS.md` and [report 001](../reports/001_report_draft-quality-baseline.md#after-issue-006).

- Correction to item 1: the unit list was in one place (`_parseObservationValues`), not four; the generic-row patterns had their own unit group, which now also accepts µ/μ.
- Item 4 was done now rather than after real fixtures: a conservative pairing pass (exact counts, at most two header lines between blocks), plus a fix it exposed in the text loop (a name under another bare name took the column's first value).
- Tests: `test/unit/ai/extractor_issue006_test.dart` (units, grouped numbers in values and ranges, digits in names, inner hyphens, column pairing including three cases that must not pair); benchmark floors raised; fixture 07 added as an untargeted check.
- Not covered by tests: the ML Kit layout path, which shares the fixed helpers but needs page images.

