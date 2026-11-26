---
title: Fix the extractor cases from the image field test
description: Plan for issue 007. Misfiles first, then values, units and ranges as printed, then dictionary gaps, then a "check this value" hint on draft rows that look misread. Each case gets a failing fixture before its fix.
status: closed
createdDate: 2026-11-26
modifiedDate: 2026-11-26
---

Answers [issue 007](../issues/007_issue_extractor-cases-from-the-image-field-test.md).

## Ground rules

- The spec keeps on-device extraction as it is. Changes in `lib/core/ai/local_document_extractor.dart` and the dictionary are bug fixes (the extractor reads what is printed, under the right test), as in D-045. They reach the flagship path too, so each goes in `docs/DECISIONS.md`.
- New behaviour (the "check this value" hint) lives only in the draft path (`OnDeviceDrafts`, `DraftReviewScreen`), as in D-042 and D-044. The flagship path does not change beyond the fixes.
- Every case gets a failing test or fixture first. Synthetic fixtures use fictional names. One commit per step.
- The layout path (`extractFromRecognizedText`) shares `_parseObservationValues`, `_nameEnd` and the dictionary, so steps 2–4 and 6 reach it. Steps that change the text loop (1a, 1d) need the same rule in the layout path's row join; it can only be tested on a phone.

## Step 0: baseline and fixtures

1. The runner is committed (`d4e59ad`, psm 4 on a 2x greyscale copy). Add SVG input: decode the embedded PNG.
2. Save the 11 OCR texts to the git-ignored `test/benchmark/fixtures/draft_reports/real/`, with names, IDs, phones and every date except the report date removed. Write each `expected.json` from the image, not the app (the row values are on the results page linked in issue 007). The benchmark prints these without gating: this is the baseline.
3. Add synthetic fixtures `08`–`11`, one per group below, each failing before its step:
   - `08_misfiles`: patient line with "sat", IgE, ionic calcium, section header followed by another test, PDW-CV + PDW-SD.
   - `09_printed_values`: negative value, `10^6/µL` / `10^3/µL` / `10^9/L` units, cu.mm and lac/cmm spellings, a stray digit before the value.
   - `10_bands_and_names`: lipid row with an interpretation band, header glued to its row, OCR junk before names.
   - `11_cbc_spellings`: Total Leucocytes Count, Neutrophil Percentage, Plateletcrit, P-LCR, P-LCC, Blood Sugar Random.

## Step 1: a value never lands under the wrong test (issue items 1–5)

- **1a. Patient-detail lines are not result rows.** Skip a line when it carries a patient or report label (name, age, sex/gender, `NN years/yrs` + male/female, ref by, registered/collected/received/reported on, phone/mobile, UHID/patient ID/PID, sample ID, barcode, lab no., bill/invoice). Text loop and layout rows. Test: the exact age line gives no row; a real row containing "male" or a date in its method text still reads.
- **1b. Aliases that lose a symbol when cleaned match only exactly.** Today only `sat %` → `sat` (`na+`, `k+`, `cl-` already fall under the 3-character skip). Keep the rule general: when `_cleanString(alias)` differs from the alias and is under 4 characters, it is exact-only.
- **1c. The substring fallback must start at a word.** In `matchCanonicalCode`'s last loop, require the key at the start of a word (`(^|\s)key`), so `globulin` no longer matches inside `immunoglobulin`. Keep the glued-suffix case it exists for (`hemoglobin13 5`). Add an IgE test (`IGE_TOTAL`: `ige`, `total ige`, `serum ige`, `immunoglobulin e`, `immunoglobulin ige`; no default range, the cut-off depends on the lab).
- **1d. Don't join a header with another test's row.** In the text loop, don't append the next line when it matches a test and has its own value after the name. When it matches the same test, parse the next line alone, so its name wins ("Hemoglobin (Hb)", not "HEMOGLOBIN Hemoglobin (Hb)"). Same rule in the layout path's next-line join (`_extractObservationFromLine`).
- **1e. PDW-CV and PDW-SD get their own codes**, as RDW did in D-043. Plain "PDW" stays on `PDW`.
- **1f. `CALCIUM_IONIZED` gains `ionic calcium`.**
- Tests: `test/unit/ai/extractor_issue007_test.dart` and `dictionary_coverage_test.dart` (no alias claimed twice, the IgE line → `IGE_TOTAL`, "Globulin" alone still → `GLOBULIN`).

## Step 2: the value is the printed value (items 6, 8)

- **2a. Keep a minus sign** that sits right before the value and is not a range separator (preceded by start, space or `:`, not by a digit). `valueText` "-23.5", `valueNumeric` -23.5. Ranges unchanged.
- **2b. Mark an ambiguous value.** When two or more bare numbers sit between the name and the unit or range, keep taking the first (layouts with "result, previous result" depend on it) but set the row's `confidence` below the draft threshold (0.5 instead of 0.92). No schema change: `ObservationEntry.confidence` exists. Step 5 turns it into a hint.

## Step 3: units and ranges as printed (items 7, 10, 11)

- **3a. Power-of-ten units.** `_unitRegex` gains `10^3/µL`, `10^6/µL`, `10^9/L`, `10^3 cells/µL`, `x10³/µL`, `10³/µL` with OCR variants (`10°6`, `10*6`, spaces around `^` and `/`). Because the scan runs left to right, these win over the trailing `/µL`. `standardizeUnit`: `10⁶/µL` → `million/μL` (same unit, keeps trends joinable), `10³/µL` and `thou/µL` → `10³/μL`, `10⁹/L` → `10⁹/L`. `OnDeviceDrafts`' printed-unit check accepts the printed spellings. Record the mapping in DECISIONS (trends never mix units, so the choice matters).
- **3b. Count and mass spellings:** `mil/cu.mm`, `mill/cumm`, `million/cu.mm` → `million/μL`; `cell(s)/cu.mm`, `/cu.mm`, a bare `cumm` after a count → `/μL`; `lac(s)/cmm`, `lakh/cmm` → `lakh/μL`; `gms/dl` → `g/dL`; `g%` → `g/dL`; `kUA/L` kept as is.
- **3c. Interpretation bands are not ranges.** A range followed (after optional `-` or `:`) or preceded by a category word (desirable, borderline, optimal, near optimal, normal, high, low, risk, deficient, insufficient, sufficient, toxic) is a band. When the only range-like text on the row is bands, leave the printed range empty (the draft shows none; the flagship path keeps its dictionary default as today).

## Step 4: dictionary 1.2.0 (item 13)

- `WBC_COUNT`: `total leucocytes count`, `total leucocyte count`, `leucocyte count`, `total leukocytes count`.
- `NEUTROPHILS`, `LYMPHOCYTES`, `MONOCYTES`, `EOSINOPHILS`, `BASOPHILS`: singular name, `<name> percentage`, `<name> %`. Test: the absolute counts still resolve to their `_ABS` codes (the existing "CBC with absolute counts" test, plus the 323-style lines).
- New tests: `PCT` (plateletcrit; `plateletcrit`, `platelet haematocrit`, `platelet hematocrit`), `P_LCR`, `P_LCC`, `PDW_CV`, `PDW_SD`, `IGE_TOTAL`.
- `GLU_RANDOM`: `blood sugar random`, `blood sugar (random)`, `glucose random`.
- Bare `pct` exact-only for now: in biochemistry, PCT means procalcitonin (not in the dictionary yet). Decide when procalcitonin is added.
- Version 1.1.0 → 1.2.0. Same integrity tests as D-043.

## Step 5: "check this value" on draft rows (item 9, plus 2a and 2b)

- `DraftResult.check`: null, or a short reason. `OnDeviceDrafts` sets it when:
  - the printed range is closed (low > 0 and high) and the value is over 5× the high or under a fifth of the low;
  - the value is negative and the printed low is 0 or more;
  - the extractor marked the value ambiguous (confidence below 0.6, step 2b).
- Open ranges (`< 5`) only get the negative check: CRP or IgE many times the cut-off is a real result.
- `DraftReviewScreen` shows "Check this value against the report" under the value field, from `SwaivaColors` tokens only. Saving is still allowed; the person decides.
- Tune the factor on the synthetic set and the 11 `real/` fixtures, and record the false flags. Known trade-off: a very low real platelet count (20,000 against 150,000–450,000) gets the hint. The wording stays neutral.
- On the field-test set this catches creatinine 84, calcium 82, Hb 125 (psm 6), MCHC 3, lymphocytes 2, the two negative monocyte values and basophils 105. It cannot catch misreads that stay in range (MCH 26.7 → 27) or that hit the range too (MCH 326 against a misread 260–320).
- Tests: `on_device_drafts_test.dart` (each trigger, no hint on normal or open-range highs), widget test for the hint.

## Step 6: names (item 12)

- Drop leading OCR junk from the printed name: tokens with no letters, a lone lowercase letter, or a short token starting with a bracket or symbol (`©`, `[sm`, `|`, `\`, `a`, `ro)`). Keep the rest of the printed name ("Total Red Blood Cell (RBC)").
- The D-044 guard stays: a cleaned name must still lead back to its test.

## Step 7: close out

- Raise the synthetic floors to the new numbers. Rerun the runner on the 11 images and the benchmark on `real/`, and add the before and after numbers here. Expected on the field-test set: about 100 of 138 rows right, against 89. The rest are OCR misreads, small images and report misprints.
- DECISIONS: D-046 (extractor and dictionary fixes, items 1–4 and 6), D-047 (draft-row check hint).
- `flutter analyze` clean, `flutter test` all passing; close issue 007.
- On a phone, when one is connected: import the same 11 images, compare ML Kit's rows with the tesseract numbers, and decide whether small images need an "image too small, retake" prompt.

## Not in this plan

- Two reports in one image (needs a report split, not a parser fix).
- Word results (Negative, morphology): needs section awareness, as plan 001 noted for urine routine.
- Report misprints (MCHC labelled as MCH, "Blood Morphology 12.4 %"): drafts show what is printed; step 5 flags the impossible ones.
- OCR quality itself (tesseract vs ML Kit, small or annotated photos).

## Progress

- **Step 0 done (26 Nov 2026).**
  - Runner: `.svg` input (the largest embedded PNG or JPEG is OCR'd); `SWAIVA_REPORT_SAVE` no longer lets `12.jpg` and `12.jpeg` overwrite each other.
  - `real/` (git-ignored): the 11 OCR texts as `01_cbc_watermark` … `11_asma_word_result`, from `/archive/Downloads/swaiva` (psm 4, 2x grey). Removed: names, IDs, phones, addresses, emails, web addresses and every date that is not the report date (same-day registered/collected dates stay; they add nothing). Age and sex lines stay, since item 1 is about them. `expected.json` written from the images (value, unit, range as printed): 134 rows. The kidney graphic's second report repeats four tests (urea, creatinine, sodium, potassium); one report per import, so those four are left out (138 − 4). Tests the dictionary lacks are marked `not_in_dictionary` until steps 1 and 4 add them.
  - Benchmark: optional `name` per expected row (printed name, or the dictionary name D-044 falls back to), "Name right" column and floor.
  - **Baseline, real set:** rows found 101/134, values 87/134, units 64/101, ranges 87/101, 2 extra rows (IgE as Globulin, PDW-SD as PDW), dates 7/9. The field test's 89/138 counted those two as right because the values matched.
  - **Synthetic 08–11, run before any fix** (then held back; each is committed with the step that makes it pass, so every commit stays green on the floors):
    - `08_misfiles` 10 rows: found 6, values 3, 2 extra rows (age line → Transferrin Saturation 33; PDW-SD → PDW). IgE → Globulin 160.50, ionic calcium → Calcium 1.14, RBC took haemoglobin's 13.6 under the "Erythrocytes Count (RBC)" header. The "(Male)" testosterone row and the HbA1c row with a date in its method text read correctly (guards for 1a).
    - `09_printed_values` 10 rows: values 8 (monocytes 2.5 for -2.5; lymphocytes 2 for 31), units 2/10 (power-of-ten units read as `/μL`; gms/dl, g%, lac/cmm, cells/cu.mm, /cu.mm blank).
    - `10_bands_and_names` 10 rows: ranges 7/10 (bands read as ranges), names 4/10 ("HEMOGLOBIN Hemoglobin (Hb)", "©", "[sm", "a", "|", "ro)" kept).
    - `11_cbc_spellings` 12 rows: found 2/12.
  - Full suite before any change: 587 passed, 1 failed: `test/dod/pairing_done_test.dart` "Phase 4" checks that the alert's text has no "110", and its `expireAt` timestamp that run was `…11:44:22.110984`. A flaky test, not caused by this plan; left alone.
- **Step 1 done (26 Nov 2026).** D-046 started.
  - 1a `LocalDocumentExtractor.isPatientDetail` (one regex of labels), used in the text loop, the layout rows and the layout lines fallback; a patient line is never joined as a value.
  - 1b/1c in `BiomarkerDictionary`: symbol-losing short keys are exact-only; the fallback is `(^|\s)key`; patterns compiled once per key.
  - 1d one rule, `_nextRole` (join / replace / none), shared by the three loops; the layout loops skip the replaced row so it is not read again as a generic row (that duplicate also happened before, after a join).
  - 1e/1f dictionary: `PDW_CV`, `PDW_SD`, `IGE_TOTAL`, "ionic calcium" (105 tests; version bump in step 4).
  - Pulled forward from 3b: `kUA/L` and `kU/L` in `_unitRegex`, so fixture 08's IgE row keeps its unit and the unit floor (0.98) holds.
  - Tests: `test/unit/ai/extractor_issue007_test.dart` (written first, failed to compile without `isPatientDetail`), `dictionary_coverage_test.dart` +14 (9 failed before). Fixture 08 committed: 10/10 rows, values, ranges; units 10/10.
  - Synthetic 62/62 rows and values, units 60/61, ranges 61/61. Real: rows 105/134, values 91/134 (was 87), units 67/105, ranges 90/105, extra rows 0 (was 2).
  - `flutter analyze` clean; `flutter test` 617 passed.
- **Step 2 done (26 Nov 2026).** In `_parseObservationValues`, so every path gets it.
  - 2a minus sign kept per the rule; `_pairColumns` value lines accept `-`.
  - 2b "bare" means a number with whitespace or the line's ends on both sides, so "1st" (ESR "mm 1st hr") and "10^6" do not count. The boundary is the first unit or range after the value; with neither, nothing is marked. Confidence is the lower of the path's own and 0.5.
  - Tests: +6 in `extractor_issue007_test.dart` (3 failed before; one test line was itself wrong, "13- 15.2" is a range, and was replaced).
  - Real: values 93/134 (was 91: the two negative monocyte values). Synthetic unchanged (fixture 09 waits for step 3's units).
  - `flutter analyze` clean; `flutter test` 623 passed.
- **Step 3 done (26 Nov 2026).**
  - 3a/3b as planned, plus `10^5/µL` → `lakh/μL` and `pL` inside a power-of-ten unit (OCR for µL). `LocalDocumentExtractor.printedUnits` feeds the drafts' printed-unit check.
  - Regression caught on the real set and fixed before commit: the new printed-unit scan found `/uL` inside `1045/uL` (OCR's 10^5/µL on the platelet row) and so let WBC show the dictionary default `/μL` (10³ off). Slash units glued to digits are no longer units; both rows are blank, as before.
  - 3c rule refined after checking it against the real texts: `high`, `low`, `normal` need ':' or '-' to mark a band (they are also status flags: "Hemoglobin (Hb) 12.5 Low 13.0-17.0", summary row "SGPT (ALT) 68 U/L 0-41 High"); a band word followed by ':' labels the next range. Added prediabetes/diabetes.
  - Tests: +9 (6 failed before; two 3b tests first passed by accident, because the extractor falls back to the dictionary unit, and now go through drafts).
  - Fixture 09 committed: 10/10 rows, units, ranges; values 9/10. The miss is the stray-digit row ("Lymphocytes 2 31 %"), kept on purpose by 2b and flagged in step 5. Synthetic value floor 1.0 → 0.98 for that row, with the reason in the floors comment.
  - Synthetic 72/72 rows, values 71/72, units 70/71, ranges 71/71. Real: values 93/134, units 80/105 (was 67), ranges 91/105 (was 90).
  - `flutter analyze` clean; `flutter test` 631 passed.
- **Step 4 done (26 Nov 2026).** Dictionary 1.2.0, 110 tests.
  - As planned, plus: `exact_aliases` in the JSON (the code `PCT` would otherwise match the word "pct" anywhere, procalcitonin included); `NLR` and `PLR`, and "<cell> count" spellings on the absolute-count codes, because the singular names took those rows.
  - Found by the real set, fixed here: a draft row could show the dictionary's unit when none was read on it, if that unit was printed on any other row (watermark CBC: WBC "109 /L" showed `/μL`). `printedOnly` on both extractor entry points; drafts and `MlKitOcrReader` use it. `ratio` became a unit token (after the value only).
  - Tests: `dictionary_coverage_test.dart` +40 (32 failed before), `extractor_issue007_test.dart` +1. Fixture 11 committed: 12/12 on every measure. Real fixtures' `not_in_dictionary` flags removed for the new codes (local, git-ignored).
  - Synthetic 84/84 rows, values 83/84, units 83/83, ranges 83/83. Real: rows 111/134, values 99/134 (was 93), units 87/111, ranges 97/111.
  - `flutter analyze` clean; `flutter test` 670 passed.
- **Step 5 done (26 Nov 2026).** D-047.
  - `DraftResult.check`, `OnDeviceDrafts.checkFor` (`checkFactor` 5.0), hint in `DraftReviewScreen` (cleared when the value is edited), contrast pair in `contrast_test.dart`.
  - Rule as planned. Where the plan disagrees with itself: it lists "basophils 105" among the catches, but its rule (closed range = bottom above 0) treats that row's 0-0.2 as a cut-off, so it is not flagged. The rule was kept; recorded in D-047.
  - Benchmark: "Wrong, flagged" and "Right, flagged" columns; synthetic floor `maxWrongUnflagged: 0` (fixture 09's stray digit is flagged).
  - Tuning (real set): factor 3 → 7/12 wrong flagged, 7 right flagged; 5 → 7/12, 5; 10 → 6/12, 4. Kept 5. False flags listed in D-047.
  - Tests: `on_device_drafts_test.dart` +7, `test/widget/draft_check_hint_test.dart` (4), contrast +2. Unit tests failed to compile before `check` existed.
  - `flutter analyze` clean; `flutter test` 683 passed.
- **Step 6 done (26 Nov 2026).** D-046 bullet "OCR junk in front of a name".
  - `_dropLeadingJunk` in `_parseObservationValues`, so the text, layout and column paths all get it. Rule as planned, limited to the text before the earliest alias and stopped at the first real word; `%` and digits are never junk.
  - Beyond the plan: "haematocrit" on `PCV` (real report 02 printed "PCV (Haematocrit)" and the name was cut to "PCV").
  - Fixture 10 (bands and names) committed: 10/10 on every measure (before step 3: ranges 7/10, names 4/10; before this step: names 5/10). Printed names added to four real fixtures (54 rows, local): 45/54 → 54/54.
  - Tests: `extractor_issue007_test.dart` +5 (4 failed before; the D-044 one passed already).
  - `flutter analyze` clean; `flutter test` 688 passed.
- **Step 7 done (26 Nov 2026).** Plan closed; issue 007 closed.
  - Synthetic floors: units 0.98 → 1.0 (the rest were already at the new numbers: recall, ranges and names 1.0, values 0.98 for fixture 09's flagged row, no extra rows, no unflagged wrong value). Synthetic 01–11: 94/94 rows, values 93/94, units 93/93, ranges 93/93, names 10/10.
  - Runner rerun on the 11 images (`SWAIVA_REPORT=/archive/Downloads/swaiva flutter test tool/extract_report_test.dart`): tesseract's text is byte-identical to step 0's, and scoring that raw text with the benchmark's own code gives the same numbers as the de-identified `real/` set, so de-identification changed nothing.
  - Before and after, real set (134 rows):

    | Measure | Baseline (step 0) | After step 7 |
    |---|---|---|
    | Rows found | 101 | 111 |
    | Values right | 87 | 99 |
    | Units right | 64/101 | 87/111 |
    | Ranges right | 87/101 | 97/111 |
    | Names right | 45/54 (measured before step 6) | 54/54 |
    | Extra rows (misfiled tests) | 2 | 0 |
    | Wrong values with a check hint | – | 7/12 |
    | Report dates | 7/9 | 7/9 |

  - Field-test count (138 rows, the 4 second-report repeats counted as missed): 99 right, against 89 (87 without the two misfiles the field test counted as right). The plan expected about 100.
  - The 35 rows still not right: 28 are OCR on the two small images (`10_cbc_small_photo_pen_circle` 20 of 20, `09_hemogram_small_scan` 8 of 15); 4 are decimal points OCR dropped on larger images (creatinine 84, calcium 82, RBC 2, MCH 27; three of them flagged); 2 are report misprints (MCHC printed as "MCH", "Blood Morphology 12.4 %"); 1 is "PCT 2 H %", which no longer matches because `PCT` is exact-only (D-046; the value is also a misread, plateletcrit is 0.17–0.35).
  - D-046 and D-047 final. `flutter analyze` clean; `flutter test` 688 passed.
  - **Open (needs a phone):** import the 11 images on a phone, compare ML Kit's rows with these tesseract numbers, and decide whether small images (375–502 px wide) need an "image too small, retake" prompt. Not done here; no device was connected.
  - Flaky test seen during this plan, not touched: `test/dod/pairing_done_test.dart` "Phase 4" fails when the alert's `expireAt` timestamp happens to contain "110" (the test checks that "110", the report's glucose value, appears nowhere in the alert, and the timestamp is part of the alert). It passed on every full run after.
