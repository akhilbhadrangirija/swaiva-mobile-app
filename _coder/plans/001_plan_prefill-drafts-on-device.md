---
title: Pre-fill the review screen from on-device extraction, widen the dictionary, measure drafts
description: Plan for issue 001. Everyday phones get rows read on the phone instead of an empty manual form; the dictionary gains the missing common tests; a benchmark measures draft quality.
status: wip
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
6. **Dictionary v6:** add the missing common tests with printed aliases (absolute counts, MPV, PDW, RDW-SD, urine routine values, folate, magnesium, bicarbonate, LDH, amylase, lipase, Lp(a), UACR/microalbumin, eAG, prolactin, testosterone, cortisol, FSH, LH, apolipoproteins). Test: every code unique, no alias claimed by two codes, every new alias resolves to its own code.
7. **Draft benchmark:** extend the golden benchmark with a draft-quality measure (recall and value accuracy per layout) over the existing fixtures, and a fixture folder that takes the owner's de-identified OCR text of real reports when available.
8. Record the decision as D-042 in `docs/DECISIONS.md`; `flutter analyze` and `flutter test` clean; one commit per step group.

## Not in this plan

- Flagship path stays on the prototype's extract-and-save flow (spec: "on-device extraction stays as it is").
- Real report layouts: needs de-identified OCR text from the owner; the harness is ready for it (step 7).

## Progress

- **Steps 1–5 done (25 Nov 2026), not committed yet.**
  - `LocalDocumentExtractor.extractFromText` (pure); `extractAndSaveFromText` calls it then saves in the old order.
  - `lib/features/extraction/domain/on_device_drafts.dart`; `DraftSource.onDevice`; `DraftResult.isPrintedIn` shared with `CloudExtractor`.
  - Units: a plain "is it printed" check dropped standardized spellings (`lakh/cumm` → `lakh/μL`), so a unit is also kept when a printed token standardizes to it.
  - `OcrText.localRows` from `MlKitOcrReader`; `ReportReadFlow` uses them (or the text fallback) on the manual path and when Gemini fails or finds nothing.
  - Tests: `test/unit/extraction/on_device_drafts_test.dart` (6), `test/widget/report_read_flow_test.dart` (+6, old 5 unchanged).
  - D-042 recorded. `flutter analyze` clean; `flutter test` 498 passed.
  - Seen once in a full run and not reproduced in three more: `family_alerts_test.dart` "sharing on: one alert…" failed under load; passes alone with and without these changes. Worth a look separately.
- **Open:** step 6 (dictionary v6), step 7 (draft benchmark; real layouts need the owner's de-identified OCR text), step 8 commits.
