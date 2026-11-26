---
title: Extractor cases found by the image field test
description: Eleven sample lab-report images run through the on-device text extractor on a computer gave 89 of 138 rows right, 14 wrong and 35 missed. Lists each case with its cause, confirmed by running the failing OCR lines through the extractor.
status: closed
createdDate: 2026-11-26
modifiedDate: 2026-11-26
---

Found with `tool/extract_report_test.dart` (tesseract psm 4 on a 2x greyscale copy, then `OnDeviceDrafts.fromText`) on 11 public sample report images, checked row by row against the printed values. Results page: https://claude.ai/artifact/Uzs2uvz9PLcBJESWN8fSFv (owner only). Tesseract stands in for ML Kit, so OCR-side numbers will differ on a phone; parser-side causes are the same, because the layout path shares `_parseObservationValues` and the dictionary.

Causes below were confirmed by running each failing line through `extractFromText` / `OnDeviceDrafts.fromText` and `BiomarkerDictionary.matchCanonicalCode`.

## A value under the wrong test, or a non-result saved as a result

1. **An age read as a result.** `"Age/Gender : 33 Years/Male … rate sat"` → `TRANSFERRIN_SAT` 33. The alias `sat %` cleans to `sat`, which then matches as a word inside any line. No rule keeps patient-detail lines (age, sex, dates, phone, IDs) out of the row search.
2. **IgE filed as Globulin.** `"IMMUNOGLOBULIN IgE, SERUM 160.50 … kUA/L"` → `GLOBULIN` 160.50 g/dL. The 4+ character substring fallback in `matchCanonicalCode` finds `globulin` inside `immunoglobulin`. The dictionary has no IgE test.
3. **Ionic calcium filed as total calcium.** `"IONIC CALCIUM 1.14 mmol/L"` → `CALCIUM`. `CALCIUM_IONIZED` has `ionized`/`ionised` but not `ionic`.
4. **A section header takes the next row's value.** `"Erythrocytes Count (RBC)"` (header) then `"Hemoglobin 15 g/dL 13-18"` → RBC 15. The text loop joins a bare name with the next line even when that line is another test with its own value.
5. **PDW-CV and PDW-SD share one code** (`PDW`), so the second row of a report is always dropped.

## The value or unit differs from what is printed

6. **Minus sign dropped.** `"Monocytes Percentage -23.5 % 2-10"` → 23.5. `_num` has no sign.
7. **Power-of-ten units lose their scale.** `"5.5 10^6 /µL"` → unit `/μL` (a factor of 10⁶); `10^3/µL`, `10^3cells/uL`, `10^9 /L` likewise or blank. `_unitRegex` has no power-of-ten units, so it matches the trailing `/µL`.
8. **Noise before the value wins.** `"MCHC 3 328 a% 315-365"` → 3; `"LYMPHOCYTES 2 20 * 20.0 - 45.0"` → 2. The first number outside the range is taken.
9. **Lost decimal points pass every check** (OCR): creatinine 8.1 → 84 (range 0.55–1.1), calcium 8.2 → 82 (8.8–10.6), Hb 12.5 → 125 (13–17, psm 6 only), MCH 32.6 → 326. `DraftResult.isPrintedIn` passes because the wrong number is in the OCR text. 12 of the 14 wrong values are this kind.

## Ranges, units and names

10. **Interpretation band read as the range.** `"HDL Cholesterol 40 40-59 - Borderline High mg/dl"` → range 40-59.
11. **Unit spellings not recognised** (row kept, unit blank in the draft): `mil/cu.mm`, `mill/cumm`, `cell/cu.mm`, `cumm`, `lac/cmm`, `thou/µl`, `gms/dl`, `g%`, `kUA/L`.
12. **Names:** a section header glued on (`"HEMOGLOBIN Hemoglobin (Hb)"`); OCR junk kept at the start (`"© Mean Corpuscular Volume"`, `"[sm Packed Cell Volum (HCT)"`).

## Rows missed although the text was clean (dictionary gaps)

13. `Total Leucocytes Count`, `Neutrophil Percentage`, `Lymphocyte Percentage` (singular forms and "leucocyte" spellings missing); `Plateletcrit (PCT)`, `PCT`, `P-LCR`, `P-LCC` (no test); `Blood Sugar Random` (word order missing from `GLU_RANDOM`).

## Not extractor bugs (recorded so they are not chased)

- Small images (375–502 px wide) and a pen circle over the table: OCR loses most rows. Measure ML Kit on a phone before deciding anything.
- Printed by the report itself: MCHC labelled "Mean Corpuscular Hemoglobin" (reads as MCH), "Blood Morphology 12.4 %", basophil count 105 with range 0–0.2.
- Two reports in one image: the second value of each test is dropped (one report per import).
- Word results (Negative, morphology) are not drafted; separate change (see plan 001, "Not in this plan").

## Done when

See [plan 002](../plans/002_plan_fix-extractor-field-test-cases.md).

## Resolution (26 Nov 2026)

Fixed by plan 002 (D-046, D-047): items 1–8 and 10–13. Item 9 (lost decimal points) can't be fixed in the parser; draft rows whose value is negative, far outside the printed range, or read among other numbers now ask for a check. On the same 11 images: 99 of 138 rows right (was 89), no value under the wrong test, 7 of the 12 remaining wrong values flagged. "PCT" printed alone no longer matches (PCT is also procalcitonin; D-046). The phone check of ML Kit on these images is still open (see the plan).
