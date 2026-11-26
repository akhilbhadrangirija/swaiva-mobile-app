# Draft-quality fixtures

Used by `test/benchmark/draft_quality_benchmark_test.dart` (issue 001, plan step 7). Each fixture is a pair:

- `NAME.txt`: the report's OCR text, as the phone reads it.
- `NAME.expected.json`: the rows a person would enter from that report.

```json
{
  "source": "synthetic | real",
  "layout": "One line on what is special about this layout.",
  "report_date": "2026-08-12",
  "rows": [
    {"code": "GLU_FASTING", "value": "112", "unit": "mg/dL", "range": "70 - 100"},
    {"code": "EAG", "value": "137", "unit": "mg/dL", "range": ""},
    {"code": "VIT_D_25OH", "value": "18.5"}
  ]
}
```

- `code`: a code from `assets/data/biomarker_dictionary.json`. For a test that is not in the dictionary, add `"not_in_dictionary": true` and use the code `DraftSaver.codeFor` makes from the name (upper case, non-letters as `_`).
- `value`: as printed. Values compare as numbers (`7,800` = `7800`), words compare ignoring case.
- `unit`, `range`: as printed. Leave the key out to skip scoring it. `"range": ""` means no range is printed and none should be filled in.
- `name`: optional, the test name as printed (case and spacing ignored). The dictionary's name for the test also counts, since a draft shows it when the printed name leads to another test (D-044). Leave it out to skip scoring names.
- `report_date` is optional (`YYYY-MM-DD`).

## `synthetic/`

Committed. Made-up reports with fictional names, each built around one OCR quirk (see `layout`). The benchmark gates on floors for this set, so a change that makes drafts worse fails the test.

## `real/`

**Git-ignored, never committed.** De-identified OCR text of real reports, scored and printed but not gated on floors. A pre-filled value that is not printed in the text fails either set. To add one:

1. Get the text: for a PDF with a text layer, `pdftotext -layout report.pdf NAME.txt`; for a photo or scan, the phone's OCR (the same text the app reads).
2. Remove the person's name, age, sex, phone, IDs (patient, sample, UHID, Aadhaar), address, doctor and lab names, and every date except the report date (shift it if you prefer). Keep the test rows and their layout exactly as they are.
3. Write `NAME.expected.json` from the paper report, not from the app's output.

To see what the extractor reads from a report file on your computer before writing a fixture (PDF, `.txt`, or a photo when `tesseract` is installed), run `SWAIVA_REPORT=path/to/file-or-folder flutter test tool/extract_report_test.dart`. `SWAIVA_REPORT_SAVE=<dir>` also writes the text it read, for step 1. This checks the OCR-text path only; ML Kit's layout pass runs only on a phone.

Run: `flutter test test/benchmark/draft_quality_benchmark_test.dart`. To keep the numbers, add `SWAIVA_DRAFT_BENCH_JSON=build/draft_bench.json`.
