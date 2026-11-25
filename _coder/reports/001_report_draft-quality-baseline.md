---
title: Draft-quality baseline for rows read on the phone
description: Draft-quality benchmark on synthetic report layouts, before and after the name fix (D-044) and the extractor fixes (issue 006, D-045). No real reports measured yet.
status: closed
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

For [issue 001](../issues/001_issue_read-reports-without-typing.md), [plan step 7](../plans/001_plan_prefill-drafts-on-device.md).

## What was measured

`test/benchmark/draft_quality_benchmark_test.dart` runs each fixture's OCR text through `OnDeviceDrafts.fromText` (the path an everyday phone uses when nothing is sent) and compares the rows with hand-checked expected rows. Codes come from `DraftSaver.codeFor`, so a row counts as found only if it would be saved under the right test.

- **Data:** six synthetic fixtures in `test/benchmark/fixtures/draft_reports/synthetic/`, fictional names, one OCR quirk each. **No real reports**: the numbers show which quirks break the text path, not how often they happen on real lab reports.
- **Not covered:** ML Kit's layout pass (`extractFromRecognizedText`), which needs page images and runs on the phone first; this benchmark measures the text fallback.
- Run on the host (`flutter test`), 25 Nov 2026.

## Results

Before the fix (commit `2daaf4d`):

| | Rows | Found | Value right | Unit right | Range right | Extra rows |
|---|---|---|---|---|---|---|
| All 6 fixtures | 42 | 81% (34/42) | 79% (33/42) | 94% (31/33) | 100% (33/33) | 2 |

After D-044 (a pre-filled name always leads back to its test):

| Fixture | Rows | Found | Value right | Unit right | Range right | Extra | Date |
|---|---|---|---|---|---|---|---|
| 01_colon_rows | 7 | 100% (7/7) | 100% (7/7) | 100% (6/6) | 100% (7/7) | 0 | yes |
| 02_table_flags | 7 | 100% (7/7) | 100% (7/7) | 100% (7/7) | 100% (7/7) | 0 | yes |
| 03_cbc_absolute | 14 | 100% (14/14) | 93% (13/14) | 100% (14/14) | 100% (14/14) | 0 | – |
| 04_column_order | 3 | 0% (0/3) | 0% (0/3) | – | – | 0 | – |
| 05_value_next_line | 3 | 33% (1/3) | 33% (1/3) | 100% (1/1) | 100% (1/1) | 0 | – |
| 06_bands_iron_hormones | 8 | 100% (8/8) | 100% (8/8) | 75% (6/8) | 100% (7/7) | 0 | – |
| **All** | 42 | **88% (37/42)** | **86% (36/42)** | **94% (34/36)** | **100% (36/36)** | **0** | 2/2 |

No pre-filled value was missing from the report text in any fixture (hard check).

## Findings

1. **Fixed (D-044): pre-filled rows saved under the wrong test.** The extractor strips hyphens from names ("Non-HDL Cholesterol" → "NonHDL Cholesterol"), and the saver re-matched that to total cholesterol; "RDW-CV" and "RDW-SD" got made-up codes. This came in with the pre-fill feature (`ca86428`) and is the cause of the 2 extra rows and 3 missed rows before the fix.
2. **Units: `g/dL` is read inside `µg/dL`.** Serum iron and TIBC came out in `g/dL`, a factor of a million off, and the printed-unit check passed it because `g/dl` is in the text. Also on the flagship path. [Issue 006](../issues/006_issue_extractor-bugs-found-by-the-draft-benchmark.md).
3. **Thousands commas:** "7,800 /cumm" was read as 7. Indian grouping ("2,50,000") breaks the same way. Issue 006.
4. **A digit in the test name** ("Free T4", "Free T3") counts as "this line has a value", so a value printed on the next line is never joined. Issue 006.
5. **Tables read column by column** (all names, then all values) give nothing on the text path. This is what ML Kit's layout pass is for; how often it reaches the text fallback on real phones is unknown. Issue 006.

## Next

- Real fixtures: 5–10 de-identified reports from different labs in `test/benchmark/fixtures/draft_reports/real/` (git-ignored; steps in the README there). Only these tell us how often each finding matters.
- Fix findings 2–4 (issue 006) and raise the floors in the benchmark.

## After issue 006

Same day, after the extractor fixes (D-045), with fixture `07_pipe_table_method` added. Fixtures 01–06 were written around the bugs they test, so their 100% is expected; 07 was written after the fixes as a check they were not tuned to.

| Fixture | Rows | Found | Value right | Unit right | Range right | Extra |
|---|---|---|---|---|---|---|
| 01–06 (targeted) | 42 | 100% (42/42) | 100% (42/42) | 100% (41/41) | 100% (41/41) | 0 |
| 07_pipe_table_method (untargeted) | 10 | 100% (10/10) | 100% (10/10) | 90% (9/10) | 100% (10/10) | 0 |
| **All** | 52 | **100%** | **100%** | **98% (50/51)** | **100%** | **0** |

The one miss: the A/G ratio row gets the dictionary unit "ratio", which passes the printed-unit check because "ratio" is in the test's name. No scale error, left as is.

These are still made-up layouts. Real report text is the next measurement that means anything.

