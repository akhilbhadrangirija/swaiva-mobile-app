---
title: Pre-fill the review screen from on-device extraction, widen the dictionary, measure drafts
description: Plan for issue 001. Everyday phones get rows read on the phone instead of an empty manual form; the dictionary gains the missing common tests; a benchmark measures draft quality.
status: closed
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

Answers [issue 001](../issues/001_issue_read-reports-without-typing.md).

## Current behaviour (read from the code)

- `ReportReadFlow.runIfNotFlagship` (everyday phones) runs ML Kit OCR via `MlKitOcrReader`, then either Gemini (`read_report` on) or an **empty** `DraftReviewScreen`.
- `MlKitOcrReader` already calls `LocalDocumentExtractor.extractFromRecognizedText` per page, but keeps only the report date and throws the rows away.
- `extractFromRecognizedText` is pure (no database). `extractAndSaveFromText` mixes extraction and saving.
- The extractor fills in a dictionary range when none is printed (`parsed.refLow ?? def?.refLow`) and the dictionary unit when it cannot read one. Fine for its own flagship path, wrong for drafts: a pre-filled row must show only what is printed.

## Steps

1. **Pure text extraction.** Add `LocalDocumentExtractor.extractFromText` (no database); `extractAndSaveFromText` calls it and then saves, behaviour unchanged.
2. **`OnDeviceDrafts`** (`lib/features/extraction/domain/on_device_drafts.dart`): turns extractor rows into `DraftResult(source: DraftSource.onDevice)`.
   - one row per test (first wins);
   - value kept only if printed in the OCR text (same rule as `CloudExtractor`, shared);
   - range text = the printed range only (`refRangeRaw`), never the dictionary default;
   - unit kept only if printed in the OCR text, otherwise left empty for the user.
3. **`OcrText.localRows`**: `MlKitOcrReader` keeps the rows from every page. If the layout pass finds none, `ReportReadFlow` falls back to `OnDeviceDrafts.fromText` on the OCR text.
4. **`ReportReadFlow`**: use local rows when the result would otherwise be empty: manual path (consent off, declined, cloud unavailable), and the cloud path when Gemini returns nothing or fails. Gemini rows still win when present. New banner copy says the rows were read on the phone and nothing was sent.
5. **Tests:** pure unit tests for `OnDeviceDrafts` (printed-only value, range and unit; dedupe), widget tests for the flow (consent off → pre-filled rows, no prompt, no send-log row; cloud error → local rows; cloud rows still win), existing tests unchanged.
6. **Dictionary 1.1.0:** add the missing common tests with printed aliases (absolute counts, MPV, PDW, RDW-SD, folate, magnesium, bicarbonate, LDH, amylase, lipase, Lp(a), UACR/microalbumin, eAG, prolactin, testosterone, cortisol, FSH, LH, apolipoproteins). Test: every code unique, no alias claimed by two codes, every new alias resolves to its own code.
7. **Draft benchmark:** extend the golden benchmark with a draft-quality measure (recall and value accuracy per layout) over the existing fixtures, and a fixture folder that takes the owner's de-identified OCR text of real reports when available.
8. Record the decision as D-042 in `docs/DECISIONS.md`; `flutter analyze` and `flutter test` clean; one commit per step group.

## Not in this plan

- Flagship path stays on the prototype's extract-and-save flow (spec: "on-device extraction stays as it is").
- Real report layouts: needs de-identified OCR text from the owner; the harness is ready for it (step 7).
- Urine routine: its rows share names with blood tests (glucose, protein, RBC, pus cells per field) and are mostly words (Nil, Trace, +). Matching them needs the extractor to know which section a row is in; a separate change.

## Progress

- **Steps 1–5 done (25 Nov 2026), commit `ca86428`.**
  - `LocalDocumentExtractor.extractFromText` (pure); `extractAndSaveFromText` calls it then saves in the old order.
  - `lib/features/extraction/domain/on_device_drafts.dart`; `DraftSource.onDevice`; `DraftResult.isPrintedIn` shared with `CloudExtractor`.
  - Units: a plain "is it printed" check dropped standardized spellings (`lakh/cumm` → `lakh/μL`), so a unit is also kept when a printed token standardizes to it.
  - `OcrText.localRows` from `MlKitOcrReader`; `ReportReadFlow` uses them (or the text fallback) on the manual path and when Gemini fails or finds nothing.
  - Tests: `test/unit/extraction/on_device_drafts_test.dart` (6), `test/widget/report_read_flow_test.dart` (+6, old 5 unchanged).
  - D-042 recorded. `flutter analyze` clean; `flutter test` 498 passed.
  - Seen once in a full run and not reproduced in three more: `family_alerts_test.dart` "sharing on: one alert…" failed under load; passes alone with and without these changes. Worth a look separately.
- **Step 6 done (25 Nov 2026).** Dictionary 67 → 102 tests, version `1.0.0` → `1.1.0` (D-043).
  - A probe of common row names found six rows filed under another test: RDW-SD → RDW-CV; BUN/creatinine, urea/creatinine and urine albumin/creatinine ratios → creatinine; ionized calcium → calcium; urine microalbumin → albumin. All now resolve to their own codes.
  - No default range where it depends on method, sex, age or units; risky short aliases left out (`lh`, `e2`, `abc`, `amc`, `alc`, `lp(a)`); one accepted limit ("lipoprotein and…" → Lp(a)), tested.
  - `test/unit/normalizer/dictionary_coverage_test.dart` (71): integrity, new names, the six misfiled rows, 20 existing names unchanged, everyday questions match nothing, a CBC with absolute counts keeps percent and count apart.
  - Golden benchmark unchanged (100% extraction on its generated fixtures, Q&A 19/20, same as before). `flutter analyze` clean; `flutter test` 569 passed.
  - Not done: moving already-stored misfiled rows (no real data yet; see D-043).
- **Step 6 commit `090fc10`.**
- **Step 7 done (25 Nov 2026).** Harness commit `2daaf4d`: `test/benchmark/draft_quality_benchmark_test.dart`, six synthetic fixtures, git-ignored `real/` folder with a README on how to add de-identified reports, optional JSON output (`SWAIVA_DRAFT_BENCH_JSON`).
  - First run found a bug in the pre-fill feature: the extractor's cleaned name ("NonHDL Cholesterol") was re-matched to another test when saved. Fixed in `OnDeviceDrafts` (D-044), with a unit test.
  - Synthetic set: rows found 81% → 88%, values 79% → 86%, units 94%, ranges 100%, extra rows 2 → 0. Floors raised to these numbers. [Report 001](../reports/001_report_draft-quality-baseline.md).
  - Other findings are extractor bugs that also hit the flagship path: [issue 006](../issues/006_issue_extractor-bugs-found-by-the-draft-benchmark.md).
  - `flutter analyze` clean; `flutter test` 574 passed.
- **Closed.** Left in issue 001: measuring real report layouts (owner's de-identified fixtures). Left in issue 006: the extractor bugs.
