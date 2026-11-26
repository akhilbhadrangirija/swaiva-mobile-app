---
title: Extractor bugs found by the phone-photo field test
description: Four phone photos of one lab's printed report (LFT, kidney, ESR, CBC; 35 results) gave 27 rows found and 25 values right, with one invented row. Eight causes are in the extractor and reproduce on clean single lines; the rest is tesseract on tilted photos.
status: closed
createdDate: 2026-11-26
modifiedDate: 2026-11-26
---

Found with `tool/extract_report_test.dart` (tesseract psm 4 on a 2x greyscale copy, then `OnDeviceDrafts.fromText`) and the draft benchmark, on four photos taken on 26 Nov 2026: a printed report lying on a bed, slightly tilted, one corner covered. The OCR text, de-identified, is in the git-ignored `test/benchmark/fixtures/draft_reports/real/` as `12_lft_tilted_photo`, `13_kidney_age_band_ranges`, `14_esr_interpretation_paragraph` and `15_cbc_photo_thou_units`, each with an `expected.json` written from the photo. Fix plan: [plan 003](../plans/003_plan_fix-extractor-phone-photo-cases.md).

## Results

Scored twice: the runner's own OCR, and tesseract on a deskewed copy with psm 6 (closer to a clean read, to separate OCR losses from parser bugs).

| Photo | Results | Found (runner / deskewed) | Values right (runner / deskewed) |
|---|---|---|---|
| 12 LFT | 11 | 7 / 7 | 7 / 6 |
| 13 kidney | 4 | 1 / 4 | 1 / 4 |
| 14 ESR | 1 | 1 / 1 | 0 / 1 |
| 15 CBC | 19 | 18 / 18 | 17 / 17 |
| All | 35 | 27 / 30 | 25 / 28 |

Runner OCR: units right 9/27, ranges 20/27, names 26/27, one invented row, two wrong values without a check hint (ESR, absolute monocytes). The benchmark still passes: no draft shows a value that is not in the text, and the synthetic set is unchanged (94/94).

Each cause below was confirmed by running the single line through `extractFromText` and `OnDeviceDrafts.fromText`.

## A wrong value

1. **A decimal comma is read as thousands.** `"ABSOLUTE MONOCYTE COUNT 0,17 Low"` → 17 (the photo prints 0.17); `"4,78"` → 478. `_num` accepts a comma group of two digits as Indian grouping, so `0,17` is `017`. Grouping always ends in a three-digit group and never starts with a lone 0, so neither is grouping. On the photo the row's range landed on another line, so no check hint either. The same comma stripping is in `DraftResult.valueNumeric`, `DraftResult.parseRange`, `OnDeviceDrafts.checkFor` and `observation_edit.dart`, so fixing only the extractor would still save 17. A range `"13.0 - 17,0"` is shown as `"13.0 - 17"`.
2. **The ESR unit is not a unit, so its digit becomes the value.** `"SEDIMENTATION RATE (ESR) 0-14 mm at 1 hr"` with the value `"06"` on the next non-blank line → ESR 1. `_unitRegex` knows `mm/hr` but not `mm at 1 hr` (or `mm/1st hr`, `mm in 1st hour`); the value on the next line is never looked at, because the row line already has digits after the name (`_nextRole`). Even when the value is read, the draft's unit is blank.

## A wrong range or flag

3. **An age band is read as the range.** `"UREA 11.9 18-60 yrs : 12.85-42.83 mg/dl"` → range 18–60; the same for creatinine (`"18 - 60 yrs : 0.9 - 1.3"`) and albumin (`"20-60yrs : 3.5 - 5.2"`). The first `a-b` after the value wins. The saved row is flagged low against the age band: albumin 4.8 shows as low against "20–60", and creatinine gets a false "far outside the printed range" hint. An age bound `"Adult(<60 yrs)"` is safe today only because a closed range on the same row wins over `<`.
4. **`"<1-2"` is read as `1-2`.** `"BASOPHILS 00 <1-2 %"` → range 1–2, flag low, check hint "far outside the printed range". The lab printed it as an upper limit and did not flag the value. `DraftResult.parseRange("<1-2")` gives an upper limit of 1, not 2.

## A row that is not a result, or a result under the wrong test

5. **An interpretation paragraph is read as a result.** `"… and NLR = 3.3, 46.1% COVID-19 patients with mild disease might become severe. By contrast, when age < 49.5 years old and NLR <"` → an NLR row, 3.3 %, range < 49.5. Nothing tells prose from a result row.
6. **A panel title with a stray digit takes a test's place.** OCR left `' : 7d` after `"LIVER FUNCTION TEST WITH GGT, SERUM"`; the title matches GGT, `7` (glued to `d`) is taken as its value, and because one row is kept per test (first wins), the real `"GAMMA GLUTAMYL TRANSFERASE (GGT) 48 … < 60 U/L"` row is dropped. A number glued to letters is accepted as a value.
7. **A name split over two lines files the row under the shorter test.** `"MEAN CORPUSCULAR HEMOGLOBIN 30.6 Low 31.5 - 34.5 g/dL"` then `"CONCENTRATION (MCHC)"`: the first line matches MCH, which already has its row, so the line is skipped and MCHC is missing. The text loop checks "already read" before it looks at the next line.

## Units

8. **`thou/pL` (OCR's thou/µL) is not a unit.** WBC, platelets and the four absolute counts lose their unit in the draft. D-046 accepted µ read as `p` only inside power-of-ten units. On the flagship path such a row gets the dictionary's `/μL`, so WBC 8.50 is saved as 8.5 /μL (see "Seen, not in this issue").

Minor: `"n% URIC ACID"` keeps `n%` as part of the name (`_dropLeadingJunk` keeps tokens that start with a letter).

## Not extractor bugs (recorded so they are not chased)

- Tesseract on these photos: names at the shaded left edge cut or lost (`"EA 11.9"`, `"OIC ACIP 6.1"`, creatinine's name missing) on the kidney page, all recovered by deskew + psm 6; on the LFT page the tilt splits rows (GGT's value line above its name, total bilirubin's range two lines up, `"3.5 > 5.2"` for `3.5 - 5.2`); on the CBC page the absolute monocyte and eosinophil ranges land on neighbouring lines.
- Units misread by OCR: `mg/at`, `mg/dt`, `ng/e`, `g/t`, `U/t`, `g/`, `A`, `Yr`, `Ys`, `%a`, `es`.
- ML Kit's layout pass on a phone groups by position, so the split rows may read fine there. Not measured.

## Seen, not in this issue

- On the flagship path, a row whose unit is not read gets the dictionary's unit. For counts whose printed unit has a scale (thou/µL, lakh/µL) that is off by 10³ or 10⁵. Bug 8's fix removes this case; the general rule is existing flagship behaviour and needs its own decision.
- One row per test, first wins: a later, better row for the same test (with a unit and range) never replaces an earlier one. Bug 6 shows the cost; changing it affects the two-reports case (D-046) and is left alone.

## Done when

See [plan 003](../plans/003_plan_fix-extractor-phone-photo-cases.md).

## Closed (26 Nov 2026)

All eight causes and the minor name case are fixed (D-048, commits `6d62583` to the plan 003 close-out). Photos 12–15, runner OCR / deskewed: values 25 → 28 / 28 → 31 of 35, units 9/27 → 14/28 / 11/30 → 14/31, ranges 20/27 → 23/28 / 21/30 → 26/31, no invented row and no wrong value left on either. What remains is OCR (see the plan's step 7). Still open, as in plan 002: the same photos through ML Kit on a phone. Not fixed here, as the issue recorded: a flagship row with no unit read gets the dictionary's unit, and one row per test, first wins.
