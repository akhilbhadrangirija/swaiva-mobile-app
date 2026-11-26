---
title: Fix the extractor cases from the phone-photo field test
description: Plan for issue 008. Numbers first (decimal comma through every reader), then ranges (age bands, "<1-2"), rows that are not results (prose, panel titles), wrapped names and values on the next line, then OCR'd count units. Each case gets a failing test or fixture before its fix.
status: closed
createdDate: 2026-11-26
modifiedDate: 2026-11-26
---

Answers [issue 008](../issues/008_issue_extractor-bugs-from-the-phone-photo-field-test.md).

## Ground rules

- Same as plan 002. Changes in `lib/core/ai/local_document_extractor.dart`, the dictionary and the number readers are bug fixes (the extractor reads what is printed, under the right test), so they reach the flagship path too. They are recorded in `docs/DECISIONS.md` as D-048.
- Every case gets a failing test or fixture first. Synthetic fixtures use fictional names and values. One commit per step; `flutter analyze` clean and `flutter test` green at each commit; synthetic floors never lowered.
- The text loop (`extractFromText`), the layout rows and the layout lines fallback share `_parseObservationValues`, `_nextRole` and the dictionary. A rule about the next line goes into `_nextRole` (or beside it) so all three get it. The layout path is tested only on a phone.
- After each step, rerun the benchmark on the real set (01–15) and record the numbers here. A step that makes any real fixture worse is fixed before its commit, as in plan 002 step 3.
- Status goes to `wip` at the first code edit.

## Step 0: baseline and fixtures

1. Real fixtures 12–15 are saved (runner OCR, de-identified) with `expected.json`. Keep the deskewed psm 6 texts outside the repo and score them with the same swap as on 26 Nov (copy in, run, copy back), so every step reports both columns.
2. Baseline (26 Nov 2026, `ac07443`): real 01–15, 169 rows: found 138, values 124, units 96/138, ranges 117/138, names 80/81, extra rows 1, wrong values flagged 7/14. New photos alone (35 rows), runner / deskewed: found 27 / 30, values 25 / 28, units 9/27, ranges 20/27, extra 1 / 1.
3. Synthetic fixtures, each failing before its step:
   - `12_decimal_comma`: `0,17`, `4,78`, `17,0` inside a range, beside `7,800`, `1,50,000` and `2,50,000` that must stay grouping.
   - `13_age_bands_and_open_ranges`: `18-60 yrs : 12.85-42.83`, `20-60yrs : 3.5 - 5.2`, `Children (<12 yrs) : < 30`, `Adult(<60 yrs) : 6 to 20`, `<1-2`.
   - `14_prose_and_panel_titles`: an interpretation paragraph naming NLR, CRP and MCV with numbers and `=`; a panel title with a stray glued digit above the real GGT row.
   - `15_wrapped_names_and_value_below`: MCHC split over two lines after an MCH row; AST with `(AST/SGOT)` on the next line; ESR with `mm at 1 hr` and the value on the next non-blank line.
   - `16_ocr_count_units`: `thou/pL`, `thou/pl`, `mil/pL`, `cells/pL`, `lakh/pL`, and a bare `/pL` glued to digits that must stay unread.

## Step 1: one reader for printed numbers (issue item 1)

- New `lib/core/normalizer/printed_number.dart`: `PrintedNumber.parse(String) → double?` and the pattern the extractor uses as `_num`. Grouping: Western `1,234,567` and Indian `1,50,000` (the last group is always three digits, the first never a lone `0`). Decimal comma: a comma followed by one or two digits and no more digits (`4,78`, `17,0`), or after a lone `0` (`0,17`, `0,170`). Plain decimals as today.
- Use it in `_num` and `_parseNum`, `DraftResult.valueNumeric`, `DraftResult.parseRange`, `OnDeviceDrafts.checkFor` and `observation_edit.dart`, so a typed `0,17` is 0.17 too.
- `valueText` and `refRangeRaw` show the decimal point (`0.17`, `13.0 - 17.0`): the report prints a point and OCR misread it, and the grounded-answer number check (`lib/core/ai/grounding/number_check.dart`) drops a comma between digits, so a saved `0,17` would read as 17 there too. `DraftResult.isPrintedIn` accepts a value whose point is printed as a comma, so the "never invent a value" guard still holds. The benchmark's own `_sameValue` uses the same reader.
- Known trade-off, for D-048: an OCR'd `7,80` (a lost digit of `7,800`) now reads 7.80, not 780. Both are wrong; with a closed range the check hint catches either.
- Tests: `test/unit/normalizer/printed_number_test.dart` (each form above, plus `1,234.5`, `-0,5`, empty, words), `on_device_drafts_test.dart` (the comma row keeps its check and saves 0.17), extractor tests on the real line.

## Step 2: ranges as printed (items 3, 4)

- **Age bands are not ranges.** In `_parseObservationValues`, a range or bound followed by an age word (`yrs`, `yr`, `years`, `y`, optionally `old`), glued or spaced, is an age band. It goes in the `bands` list, so it is neither the range nor the value, and it ends the ambiguity window as bands do. Covers `18-60 yrs`, `20-60yrs`, `(<60 yrs)`, `> 60 years`. The next `a-b` or bound on the row is then the range.
- **`<a-b` is an upper limit of b.** A `<`, `<=` or `≤` right before a closed range reads as low 0, high b; the printed text (`<1-2`) is kept as `refRangeRaw`. `DraftResult.parseRange` reads it the same way, so the review screen and `checkFor` agree (basophils 00 is then inside the range, no flag, no hint).
- Tests: the four age-band lines, `"BUN 6 Adult(<60 yrs) : 6 to 20"` unchanged, a real age-free range with `yrs` later in method text unaffected, and `parseRange` cases.

## Step 3: rows that are not results (items 5, 6)

- **Prose is not a row.** Measure first: the word count (tokens with two or more letters) of every line that gives a right row in synthetic 01–16 and real 01–15, and of the false rows. Set the cut-off above the longest real row line with margin (expected around 12–14 words), plus a sentence break (`. ` before a capital letter) as a second signal. Applied where `isPatientDetail` is checked (text loop, layout rows, layout lines), and never to a line joined from two. Record the measured numbers here and in D-048.
- **A number glued to letters is not a value** unless what follows is a unit from `_unitRegex`, a one-letter `H`/`L` flag followed by a non-letter, or letters followed by `/` (an OCR'd unit such as `mg/dt`, so the row is not lost). `7d` is then skipped, the title gives no row, and the real GGT row is read. `1st` and `10^6` stay as they are.
- Tests: the NLR paragraph gives no row; a short real row with `=` (`"Hemoglobin = 13.5 g/dL"`) still reads; `"14.2H"`, `"8.1mg/dl"`, `"7.8fL"`, `"0.82mg/dt"` still read; the panel-title pair gives GGT 48.

## Step 4: wrapped names (item 7)

- **A name that continues on the next line.** When the next line has no digit and a dictionary alias starts inside this row's name and ends inside that next line (`mean corpuscular hemoglobin` + `concentration`), the row belongs to that alias's test, with the joined printed name. An alias that lies wholly in the next line (`HEMOGLOBIN 14.2` then `RBC COUNT`) is not a wrap. The check runs before "already read" in the text loop, and in the layout rows and lines through the same helper as `_nextRole`.
- When the joined name matches the same test (`ASPARTATE AMINOTRANSFERASE` + `(AST/SGOT)`), the code is unchanged; the printed name gains the continuation only when it is a bracketed abbreviation, so method lines (`METHOD : DIAZO METHOD`) never join a name.
- Tests: the MCH/MCHC pair gives both rows with the right values; the AST pair; a method line under a row; `HEMOGLOBIN … / RBC COUNT …` stays two rows.

## Step 5: ESR unit and a value on the next line (item 2)

- `_unitRegex` and `standardizeUnit`: `mm at 1 hr`, `mm/1st hr`, `mm in 1st hour`, `mm/hour`, `mm 1st hr` → `mm/hr`. OCR misreads the hour word (`1 Ar`), so after `mm at 1` or `mm/1st` any word of up to four letters is part of the unit. `printedUnits` picks them up for the draft.
- `_nextRole` gains a case: a row with a name and a range or unit but no value takes the next non-blank line when that line is a value only (the `valueOnly` pattern of `_pairColumns`). Blank lines in between are skipped for this case only.
- Tests: ESR with the value on the same line and on the next non-blank line; a name + range row followed by another test's row is not joined; `_pairColumns` fixtures unchanged.

## Step 6: OCR'd count units and name junk (item 8, minor)

- `_unitRegex` and `standardizeUnit`: µ read as `p` after a count prefix (`thou`, `mil`, `mill`, `million`, `lakh`, `lac`, `cells`), as D-046 did for powers of ten: `thou/pL` → `10³/μL`, `mil/pL` → `million/μL`. A bare `/pL` (picolitre, or glued to digits) is still not a unit.
- `_dropLeadingJunk`: a token of a lone lowercase letter glued to a symbol (`n%`, `a|`) is junk; `%` alone stays (`% Transferrin Saturation`).
- Tests: each spelling, the glued `/pL` guard, the name case; the D-044 guard (a cleaned name still leads back to its test) unchanged.

## Step 7: close out

- Raise synthetic floors to the new numbers. Rerun the benchmark on real 01–15, both OCR columns for 12–15, and add before/after here.
- Expected on photos 12–15: runner OCR values 25 → about 28 of 35 (absolute monocytes, MCHC, ESR), no invented row, units about 13/28; deskewed values 28 → about 30 (MCHC, GGT), ranges for urea, creatinine and basophils right. The rest is OCR.
- D-048 in `docs/DECISIONS.md`. `flutter analyze` clean, `flutter test` all passing. Close issue 008.
- Still open from plan 002 and here: import these photos on a phone and compare ML Kit's rows with the tesseract numbers.

## Not in this plan

- OCR quality itself (tesseract settings, deskewing in the runner, unit misreads like `U/t` and `%a`). The runner could deskew by default; that changes every real baseline, so it is a separate decision.
- The flagship path's dictionary unit for a row whose unit was not read (issue 008, "Seen").
- Replacing an earlier row of the same test with a better later one (first wins stays).
- Choosing between several labelled ranges on one row (`Ambulatory : 6.4 - 8.3`, `Recumbant : 6 - 7.8`): the first is kept, as today.

## Progress

- **Step 0 done (26 Nov 2026).**
  - Real fixtures 12–15 as filed. The deskewed psm 6 texts are kept outside the repo (a job folder, one staff name removed from the CBC page's signature line) and scored by swapping them into `real/` for one run and restoring them; both columns are reported below.
  - Baseline at `40fb56a` matches the plan: real 01–15 169 rows, found 138, values 124, units 96/138, ranges 117/138, names 80/81, extra 1, wrong values flagged 7/14. Photos 12–15, runner / deskewed: found 27 / 30, values 25 / 28, units 9/27 / 11/30, ranges 20/27 / 21/30, extra 1 / 1. `flutter test`: 688 passed.
  - Synthetic 12–16 written and scored before any fix (then held back; each is committed with the step that makes it pass):
    - `12_decimal_comma` 7 rows: values 3/7 (4,78, 88,5, 0,17, 0,05 wrong; MCV 88 not flagged), ranges 6/7 (`13.0 - 17`).
    - `13_age_bands_and_open_ranges` 6 rows: ranges 1/6 (three age bands, `<12` from "Children (<12 yrs)", `1-2` for `<1-2`); creatinine and basophils flagged on right values.
    - `14_prose_and_panel_titles` 4 rows: GGT 7 from the title (unit, range, name wrong too), 2 extra rows from the paragraph (NLR 3.3, and MCV 80 from "A CRP above 10 mg/L with an MCV under 80 fL"). The CRP line first ended in "iron studies", which matched serum iron and gave no row, so it was reworded.
    - `15_wrapped_names_and_value_below` 8 rows: MCHC not found, ESR 1 with no unit, AST's name without "(AST/SGOT)". "HEMOGLOBIN …" over "RBC COUNT" and its value line, and a method line under bilirubin, read right (guards for step 4).
    - `16_ocr_count_units` 7 rows: units 2/7 (mil/pL, thou/pl, lakh/pL, thou/pL, cells/pL blank; "103/pL" rightly blank), name "n% URIC ACID".
- **Step 1 done (26 Nov 2026).** D-048 started.
  - `PrintedNumber` (`parse`, `pattern`, `withDecimalPoints`) as planned, used in every reader the plan lists and in the benchmark's `_sameValue`. Beyond the plan: generic layout rows show their value and range text with decimal points too; `isPrintedIn` no longer counts part of a comma number as printed (`17` in `0,17`).
  - Tests: `test/unit/normalizer/printed_number_test.dart` (9; failed to compile before), `test/unit/ai/extractor_issue008_test.dart` step 1 group (11; 10 failed before, the grouping one passed). Fixture 12 committed: 7/7 on every measure.
  - Synthetic 101/101 rows, values 100/101 (fixture 09's flagged row), units 100/100, ranges 100/100. Real 01–15: values 125 (was 124), ranges 118/138 (was 117). Photos 12–15, runner / deskewed: values 26 / 29 (absolute monocytes 0.17; deskewed haemoglobin `14,2`), ranges 21/27 / 21/30. No fixture worse.
  - `flutter analyze` clean; `flutter test` 707 passed.
- **Step 1 committed** as `6d62583`.
- **Step 2 done (26 Nov 2026).**
  - Age bands (`_isAgeBand`) and `<a-b` (extractor and `DraftResult.parseRange`) as planned, with one condition the plan did not have: an age band must have a range or bound after it. Without it, the real CBC photo lost "HEMATOCRIT 46.5 40 - 50 Yr" (OCR's "%" read as "Yr"); caught on the real set and fixed before the commit.
  - Tests: step 2 group in `extractor_issue008_test.dart` (7; 6 failed before, the "unchanged rows" guard passed). Fixture 13 committed: 6/6 on every measure, no flags.
  - Synthetic 107/107 rows, values 106/107, units and ranges 106/106. Real 01–15: ranges 119/138 (was 118), right values flagged 6 (was 7). Photos 12–15, runner / deskewed: ranges 22/27 / 24/30 (was 21 / 21): basophils on both, urea and creatinine on the deskewed text (their names are cut on the runner's). Runner albumin now shows "> 5.2" (OCR read "3.5 - 5.2" as "3.5 > 5.2") instead of the age band "20-60": wrong either way. No fixture worse.
  - `flutter analyze` clean; `flutter test` 714 passed.
- **Step 2 committed** as `936473a`.
- **Step 3 done (26 Nov 2026).**
  - Measured as planned (a scratch test, not kept): lines that give a right row have at most 8 words (an LDL row with three bands), none with a sentence break; the six lines that gave false rows have 15–23 words, five with a sentence break. Cut-off: more than 12 words, or more than 8 with a sentence break (`isProse`). Applied in the text loop, the layout rows, the layout lines and `_nextRole` (a paragraph is never joined as a bare name's value).
  - Glued numbers (`_gluedToWord`) as planned.
  - Tests: step 3 group in `extractor_issue008_test.dart` (6; failed to compile without `isProse`; with a stub, 4 failed and the two guards passed). Fixture 14 committed: 4/4 on every measure, no extra rows.
  - Synthetic 111/111 rows, values 110/111, units and ranges 110/110, names 11/11. Real 01–15: extra rows 0 (was 1). Photos 12–15, runner / deskewed: extra rows 0 / 0 (were 1 / 1); deskewed values 30/35 (was 29), units 12/30, ranges 25/30, names 27/30 (GGT 48 read under its own name). No fixture worse.
  - `flutter analyze` clean; `flutter test` 720 passed.
- **Step 3 committed** as `f4a6c37`.
- **Step 4 done (26 Nov 2026).**
  - `_wrapped` as planned, inside a new `_planRow` that the text loop, the layout rows and the layout lines fallback all call (wrap first, then `_nextRole`); the layout builders for rows and lines became one. Beyond the plan: the wrap looks at the next non-blank line, because the runner's OCR of the CBC photo has a blank line between every row (without it the runner's MCHC stays missing). The bracket rule also needs the bracket alone to match the same test, so "(Serum)" never joins a name.
  - Real fixture 12's expected AST name (local) changed from "ASPARTATE AMINOTRANSFERASE" to "ASPARTATE AMINOTRANSFERASE (AST/SGOT)": the photo prints the bracket on the line under the name, and the same file already joins MCHC's wrapped name.
  - Tests: step 4 group in `extractor_issue008_test.dart` (6, text and layout paths; 4 failed before, the two guards passed. The method-line guard first expected the printed name "BILIRUBIN, TOTAL", which the extractor never shows because no alias has the comma, so it now checks that "METHOD" is not in the name). Fixture 15 waits for step 5 (its ESR row).
  - Synthetic unchanged (111/111). Real 01–15: found 139 (was 138), values 126 (was 125). Photos 12–15, runner / deskewed: found 28 / 31, values 27 / 31 (MCHC on both). No fixture worse.
  - `flutter analyze` clean; `flutter test` 726 passed.
- **Step 4 committed** as `6ff9e2b`.
- **Step 5 done (26 Nov 2026).**
  - Units as planned (`mm/hour` and `mm/hrs` too). The value-below case is `_valueBelow` inside `_planRow` (it needs the line list to skip blanks), next to `_nextRole`; `_pairColumns` now uses the same value-only pattern (`_valueOnly`), unchanged.
  - Tests: step 5 group in `extractor_issue008_test.dart` (4, text, layout and draft paths; 3 failed before, the "never another test's row" guard passed). Fixture 15 committed: 8/8 on every measure.
  - Synthetic 119/119 rows, values 118/119, units and ranges 118/118, names 19/19. Real 01–15: values 127 (was 126), units 98/139. Photos 12–15, runner / deskewed: values 28 / 31, units 11/28 / 13/31; the runner's ESR is 06 mm/hr (was 1, no unit). The deskewed ESR row already had its value; its unit is printed a line above the name there, which no rule here reads. No fixture worse.
  - `flutter analyze` clean; `flutter test` 730 passed.
- **Step 5 committed** as `d74012e`.
- **Step 6 done (26 Nov 2026).**
  - Units and name junk as planned (`mill/pL`, `million/pL`, `lac/pL` too). `standardizeUnit` keeps a bare `/pL` unread: only count words get the `p` spelling.
  - Tests: step 6 group in `extractor_issue008_test.dart` (3; 2 failed before, the bare `/pL` guard passed). Fixture 16 committed: 7/7 on every measure.
  - Synthetic 126/126 rows, values 125/126, units and ranges 125/125, names 26/26. Real 01–15: units 101/139 (was 98). Photos 12–15, runner / deskewed: units 14/28 / 14/31 (were 11 / 13), deskewed names 29/31 ("n% URIC ACID"). No fixture worse.
  - `flutter analyze` clean; `flutter test` 733 passed.
- **Step 6 committed** as `330a4b0`.
- **Step 7 done (26 Nov 2026).** Plan closed; issue 008 closed.
  - Synthetic floors: values 0.98 → 0.99 (125/126; the one miss is fixture 09's stray-digit row, flagged by design); recall, units, ranges and names were already at 1.0, no extra rows, no unflagged wrong value. The "fixture set is present" check now wants 16 fixtures, not 6.
  - Before and after (both OCR columns for photos 12–15; the deskewed texts stay outside the repo):

    | Measure | Baseline (`40fb56a`) | After step 7 |
    |---|---|---|
    | Photos 12–15, values right (35 rows), runner / deskewed | 25 / 28 | 28 / 31 |
    | Photos 12–15, rows found | 27 / 30 | 28 / 31 |
    | Photos 12–15, units right | 9/27 / 11/30 | 14/28 / 14/31 |
    | Photos 12–15, ranges right | 20/27 / 21/30 | 23/28 / 26/31 |
    | Photos 12–15, names right | 26/27 / 26/30 | 27/28 / 29/31 |
    | Photos 12–15, invented rows | 1 / 1 | 0 / 0 |
    | Photos 12–15, wrong values (flagged/all) | 0/2 / 0/2 | none / none |
    | Real 01–15 (169 rows, runner): found, values | 138, 124 | 139, 127 |
    | Real 01–15: units, ranges | 96/138, 117/138 | 101/139, 120/139 |
    | Real 01–15: extra rows, wrong values flagged | 1, 7/14 | 0, 7/12 |
    | Synthetic: rows, values | 94/94, 93/94 (01–11) | 126/126, 125/126 (01–16) |

  - Against the plan's expectations: runner values 28 (expected about 28: absolute monocytes, MCHC, ESR), no invented row, units 14/28 (expected about 13/28); deskewed values 31 (expected about 30: MCHC, GGT, plus haemoglobin `14,2`), and the urea, creatinine and basophil ranges right.
  - What is left on the photos is OCR: units misread (`mg/at`, `U/t`, `%a`, `Yr`, `thow/pL`, `thou/pyl`, `thou/pt`), names cut at the shaded edge of the kidney page (runner: urea, uric acid and creatinine not found), rows split by the tilt (bilirubins, total protein, GGT on the LFT page; the absolute monocyte and eosinophil ranges on the CBC page), `(ROW)` for `(RDW)`, `40 -1 30` for `40 - 130`, `3.5 > 5.2` for `3.5 - 5.2`.
  - D-048 final. `flutter analyze` clean; `flutter test` 733 passed (688 before this plan).
  - **Open (needs a phone):** import the four photos (and plan 002's 11 images) on a phone and compare ML Kit's rows with these tesseract numbers; the prose cut-off on ML Kit rows that join a table cell with a text column beside it is unmeasured. Not done here; no device was connected.
