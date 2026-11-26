import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../database/models/document_entry.dart';
import '../database/models/medication_entry.dart';
import '../database/models/observation_entry.dart';
import '../normalizer/biomarker_dictionary.dart';
import '../normalizer/ocr_token_verifier.dart';
import '../normalizer/printed_number.dart';

class LocalExtractionSummary {
  final String? detectedProvider;
  final int? detectedReportDate;
  final List<ObservationEntry> observations;
  final List<MedicationEntry> medications;
  final String rawOcrText;

  const LocalExtractionSummary({
    this.detectedProvider,
    this.detectedReportDate,
    required this.observations,
    required this.medications,
    required this.rawOcrText,
  });
}

class _OcrRow {
  final List<TextLine> lines;
  final Rect boundingBox;
  final String text;

  const _OcrRow({
    required this.lines,
    required this.boundingBox,
    required this.text,
  });
}

/// On-device OCR and structured clinical fact extraction service.
/// Uses Google ML Kit Text Recognition with local Indian Biomarker Dictionary.
class LocalDocumentExtractor {
  final BiomarkerDictionary dictionary;
  final Uuid _uuid;

  LocalDocumentExtractor({required this.dictionary, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  /// A printed number: thousands grouping, Indian or Western (`7,800`,
  /// `2,50,000`; issue 006), a decimal comma (`0,17`, `17,0`; issue 008) or
  /// a plain decimal. See [PrintedNumber].
  static const _num = PrintedNumber.pattern;
  static final _numRegex = RegExp('($_num)');

  static double? _parseNum(String s) => PrintedNumber.parse(s);

  /// A number standing alone: not glued to letters or symbols ("1st",
  /// "10^6"), so not part of a word or a unit.
  static final _bareNumRegex = RegExp('(?<=^|\\s)(?:$_num)(?=\\s|\$)');

  /// Confidence of a row whose value is ambiguous: two or more bare numbers
  /// sit between the name and the unit or range (issue 007). Below the 0.6
  /// at which a draft row asks the person to check the value.
  static const ambiguousValueConfidence = 0.5;

  static double _confidence(double base, _ParsedLineValues parsed) =>
      parsed.ambiguous && base > ambiguousValueConfidence
      ? ambiguousValueConfidence
      : base;

  /// A row's unit and range bounds: as read on the row, with the
  /// dictionary's filled in where none was read, unless [printedOnly]
  /// (drafts show only what is printed on that row: D-042, issue 007).
  static ({String? unit, double? low, double? high}) _filled(
    _ParsedLineValues parsed,
    BiomarkerDefinition? def,
    bool printedOnly,
  ) => printedOnly
      ? (unit: parsed.unit, low: parsed.refLow, high: parsed.refHigh)
      : (
          unit: parsed.unit.isNotEmpty ? parsed.unit : def?.canonicalUnit,
          low: parsed.refLow ?? def?.refLow,
          high: parsed.refHigh ?? def?.refHigh,
        );

  /// Units as whole tokens, so `g/dL` is never read inside `µg/dL` or `fl`
  /// inside `flag` (issue 006). At one position the first listed spelling
  /// wins, so longer spellings come first.
  static final _unitRegex = RegExp(
    r'(?<![A-Za-zµμ])('
    // Powers of ten first, so they win over the "/µL" inside them; OCR reads
    // the caret as "°" or "*" and µ as "p" (issue 007).
    r'(?:x\s*)?10\s*(?:[\^°*]\s*[3569]|[³⁵⁶⁹])\s*(?:cells?\s*)?\/\s*'
    r'(?:[µμup]L|mcL|cumm|cmm|cu\.?\s?mm|L)|'
    r'[µμu]IU\/mL|mIU\/mL|mIU\/L|IU\/mL|IU\/L|kUA\/L|kU\/L|U\/L|'
    r'[µμu]g\/dL|mcg\/dL|[µμu]g\/L|ng\/dL|ng\/mL|pg\/mL|'
    r'mg\/dL|mg\/L|mg\/g|gms?\/dL|g\/dL|gm%|g%|'
    r'[µμu]mol\/L|nmol\/L|mmol\/L|mEq\/L|'
    // After a count word, OCR's "p" for µ is µL too ("thou/pL"); a bare
    // "/pL" is not (picolitre, or a garbled power of ten; issue 008).
    r'(?:lakhs?|lacs?)\/(?:cumm|cmm|cu\.?\s?mm|[µμup]L)|'
    r'(?:millions?|mill?)\/(?:cumm|cmm|cu\.?\s?mm|[µμup]L)|'
    r'thou(?:sands?)?\/(?:cumm|cmm|cu\.?\s?mm|[µμup]L)|'
    r'cells?\/(?:cumm|cmm|cu\.?\s?mm|[µμup]L|mcL)|'
    // Not glued to digits: "1045/uL" is a garbled 10^5/µL, not /µL.
    r'(?<!\d)\/(?:cumm|cmm|cu\.?\s?mm|[µμu]L)|cumm|\/hpf|'
    // ESR: "mm at 1 hr", "mm/1st hr", "mm in 1st hour", "mm/hour". OCR
    // misreads the hour word ("mm at 1 Ar"), so after "mm at 1" or
    // "mm/1st" any word of up to four letters is part of it (issue 008).
    r'mm(?:\s*\/\s*|\s+(?:at|in)\s+|\s+(?=1st))1(?:st)?\s*[A-Za-z]{1,4}|'
    r'mm\s*\/\s*(?:hours?|hrs?)|fL|pg|%|percent|ratio'
    r')(?![A-Za-z])',
    caseSensitive: false,
  );

  /// Every unit printed in [text], as written (whole tokens only).
  static Iterable<String> printedUnits(String text) =>
      _unitRegex.allMatches(text).map((m) => m.group(1)!);

  /// Words that label an interpretation band, not a reference range.
  static const _bandWords =
      r'desirable|borderline|near\s+optimal|optimal|risk|deficient|'
      r'insufficient|sufficient|toxic|pre-?diabet(?:es|ic)|diabet(?:es|ic)';

  /// Band words that are also status flags ("12.5 Low 13.0-17.0", "0-41
  /// High"): a band label only with ':' or '-' between it and the range.
  static const _statusWords = r'normal|high|low';

  static final _bandBefore = RegExp(
    '\\b(?:(?:$_bandWords)\\s*[:\\-]?|(?:$_statusWords)\\s*[:\\-])\\s*\$',
    caseSensitive: false,
  );
  static final _bandAfter = RegExp(
    '^\\s*(?:[:\\-]?\\s*(?:$_bandWords)|[:\\-]\\s*(?:$_statusWords))\\b',
    caseSensitive: false,
  );

  /// True when range [m] in [text] is an interpretation band: a category
  /// word before it ("Optimal: <100") or after it ("40-59 - Borderline
  /// High"). A word after it that ends in ':' labels the next range
  /// ("0 - 200 Desirable: <200"), not this one (issue 007).
  static bool _isBand(String text, Match m) {
    if (_bandBefore.hasMatch(text.substring(0, m.start))) return true;
    final after = text.substring(m.end);
    final word = _bandAfter.firstMatch(after);
    return word != null &&
        !RegExp(r'^[^\d<>:]*:').hasMatch(after.substring(word.end));
  }

  static final _ageAfter = RegExp(
    r'^\s*(?:years?|yrs?|y)\b',
    caseSensitive: false,
  );
  static final _rangeOrBound = RegExp(
    '(?:$_num)\\s*(?:-|to)\\s*(?:$_num)|[<>≤≥]=?\\s*(?:$_num)',
  );

  /// True when range or bound [m] in [text] is an age band: an age word
  /// follows it, glued or spaced ("18-60 yrs : 12.85-42.83", "20-60yrs",
  /// "Adult(<60 yrs)", "> 60 years"), and a range or bound comes after it,
  /// which it labels. It is neither the range nor the value. With nothing
  /// after it, it is the range and the word is a misread unit ("40 - 50
  /// Yr" is OCR's "40 - 50 %"; issue 008).
  static bool _isAgeBand(String text, Match m) {
    final age = _ageAfter.firstMatch(text.substring(m.end));
    return age != null &&
        _rangeOrBound.hasMatch(text.substring(m.end + age.end));
  }

  /// A '<' (or '<=', '≤') right before a closed range: "<1-2" is an upper
  /// limit of 2, as the lab printed it (issue 008).
  static final _upToBefore = RegExp(r'(?:<=|<|≤)\s*$');

  static final _flagAfter = RegExp(r'^[HL](?![A-Za-z])');
  static final _slashUnitAfter = RegExp(r'^[A-Za-zµμ]+/');

  /// True when letters follow the number ending at [end] in [text] and they
  /// are not a unit ("8.1mg/dl", "7.8fL"), a one-letter H/L flag ("14.2H")
  /// or an OCR'd unit with a slash ("0.82mg/dt"). Such a number is part of
  /// a word, not a value: "7d" after a panel title naming GGT took the GGT
  /// row (issue 008).
  static bool _gluedToWord(String text, int end) {
    if (end >= text.length || !RegExp(r'[A-Za-zµμ]').hasMatch(text[end])) {
      return false;
    }
    final rest = text.substring(end);
    return _unitRegex.matchAsPrefix(text, end) == null &&
        !_flagAfter.hasMatch(rest) &&
        !_slashUnitAfter.hasMatch(rest);
  }

  /// Where the matched test name ends in [text], so digits in the name
  /// (HbA1c, Free T4, Vitamin B12, 25-OH) are not read as the result.
  static int _nameEnd(String text, BiomarkerDefinition? def) {
    var end = 0;
    if (def == null) return end;
    final lowerText = text.toLowerCase();
    for (final candidate in [...def.aliases, def.name, def.code]) {
      final idx = lowerText.indexOf(candidate.toLowerCase());
      if (idx != -1 && idx + candidate.length > end) {
        end = idx + candidate.length;
      }
    }
    // Advance past trailing punctuation like ')', ']', ':', '='
    while (end < text.length && ')]:=- '.contains(text[end])) {
      end++;
    }
    return end;
  }

  /// [name] without OCR junk in front of the matched test name: marks with
  /// no letters or digits ("|", "©", "/"), a lone lowercase letter ("a"),
  /// alone or glued to marks ("n%", "a|"; issue 008), a
  /// short token that starts with a symbol ("[sm") or closes a bracket it
  /// never opened ("ro)"). Only the text before the earliest alias is
  /// looked at, and it stops at the first real word, so "Total Red Blood
  /// Cell (RBC)" and "% Transferrin Saturation" stay whole (issue 007).
  static String _dropLeadingJunk(String name, BiomarkerDefinition? def) {
    if (def == null) return name;
    final lower = name.toLowerCase();
    var start = -1;
    for (final candidate in [...def.aliases, def.name, def.code]) {
      final idx = lower.indexOf(candidate.toLowerCase());
      if (idx != -1 && (start == -1 || idx < start)) start = idx;
    }
    if (start <= 0) return name;
    var cut = 0;
    for (final token in RegExp(r'\S+').allMatches(name.substring(0, start))) {
      if (!_isJunkToken(token.group(0)!)) break;
      cut = token.end;
    }
    return name.substring(cut).trimLeft();
  }

  static bool _isJunkToken(String t) {
    if (t == '%') return false;
    if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t)) return true;
    if (RegExp(r'^[a-z][^\p{L}\p{N}]*$', unicode: true).hasMatch(t)) {
      return true;
    }
    if (t.length > 3) return false;
    if (!RegExp(r'^[\p{L}\p{N}(%]', unicode: true).hasMatch(t)) return true;
    return t.contains(')') && !t.contains('(');
  }

  /// True when a digit follows the test name: the row carries its value.
  /// A digit inside the name ("Free T4") does not count (issue 006).
  static bool _hasValueAfterName(String text, BiomarkerDefinition? def) =>
      RegExp(r'\d').hasMatch(text.substring(_nameEnd(text, def)));

  /// Labels of patient and report details: name, age, sex, "33 Years/Male",
  /// referrer, registered/collected/received/reported dates, phone, patient
  /// and sample IDs, barcode, lab, bill and invoice numbers.
  static final _patientDetail = RegExp(
    r'\b(?:'
    r'(?:patient\s*)?name\s*(?:of\s*patient\s*)?[:>=\-]|'
    r'age\s*(?:/\s*(?:sex|gender)\s*)?[:>=\-]|'
    r'(?:sex|gender)\s*(?:/\s*age\s*)?[:>=\-]|'
    r'\d{1,3}\s*(?:years?|yrs?|y)\b[\s/,\-]*(?:male|female|m|f)\b|'
    r'ref(?:erred|\.)?\s*by\b|'
    r'(?:registered|registration|collected|collection|received|reported|'
    r'reporting|report|printed|generated)\s*(?:on|at|date)\b|'
    r'(?:phone|mobile|mob|contact)\s*(?:no\.?)?\s*[:.>]|'
    r'uhid\b|patient\s*(?:id|code|uid)\b|pid\b|mrn\b|'
    r'sample\s*(?:id|no)\b|barcode\b|lab\s*no\b|(?:bill|invoice)\s*no\b|'
    r'report\s*(?:id|no)\b'
    r')',
    caseSensitive: false,
  );

  /// True when [line] carries a patient or report detail label. Such a line
  /// is never a result row, even when a word in it looks like a test name:
  /// an age was read as Transferrin Saturation 33 % (issue 007).
  static bool isPatientDetail(String line) => _patientDetail.hasMatch(line);


  /// More words than any result row: rows in the draft benchmark have at
  /// most 8 (an LDL row with three interpretation bands), the
  /// interpretation lines that gave false rows 15 to 23 (issue 008).
  static const proseWords = 12;

  /// With a sentence break, a line this long is prose too.
  static const proseWordsWithBreak = 8;

  static final _sentenceBreak = RegExp(r'[a-z]\.\s+[A-Z]');
  static final _word = RegExp(r'\S*[A-Za-z]\S*[A-Za-z]\S*');

  /// True when [line] is a sentence, not a result row: more than
  /// [proseWords] words (tokens with two or more letters), or more than
  /// [proseWordsWithBreak] with a sentence break (". " between a lowercase
  /// and a capital letter). An interpretation paragraph naming NLR with
  /// "= 3.3" was read as an NLR result (issue 008).
  static bool isProse(String line) {
    final words = _word.allMatches(line).length;
    return words > proseWords ||
        (words > proseWordsWithBreak && _sentenceBreak.hasMatch(line));
  }

  /// A line that is never a result row: a patient detail or prose. Checked
  /// on single lines only, never on two joined.
  static bool _notARow(String line) => isPatientDetail(line) || isProse(line);

  /// What the line after a test name with no value is to that row
  /// (issue 007): its value ([_Next.join]); the same test's own row under a
  /// section header ([_Next.replace]: read it alone, so its printed name
  /// wins); or not part of it ([_Next.none]: another test's row with its own
  /// value, a patient detail, or a line with no number).
  _Next _nextRole(
    String text,
    BiomarkerDefinition? def,
    String code,
    String? next,
  ) {
    if (next == null || _hasValueAfterName(text, def)) return _Next.none;
    if (_notARow(next)) return _Next.none;
    final nextCode = dictionary.matchCanonicalCode(next);
    if (nextCode != null &&
        _hasValueAfterName(next, dictionary.getDefinition(nextCode))) {
      return nextCode == code ? _Next.replace : _Next.none;
    }
    return RegExp(r'\d').hasMatch(next) ? _Next.join : _Next.none;
  }

  static final _bracketed = RegExp(r'^\([^()\d]{2,40}\)$');

  /// [text] (a row of test [code]) with its name completed by [next], when
  /// the name wraps onto that line, else null (issue 008):
  /// - another test's name starts in this row's name and ends in [next]
  ///   ("MEAN CORPUSCULAR HEMOGLOBIN 30.6 …" over "CONCENTRATION (MCHC)"
  ///   is MCHC, not MCH); a name wholly in [next] is not a wrap;
  /// - [next] is a bracketed abbreviation of the same test ("(AST/SGOT)"
  ///   under "ASPARTATE AMINOTRANSFERASE 18 …"): the printed name gains it.
  ///   Method lines and other brackets ("(Serum)") never join a name.
  /// [next] has no digit and is never a patient detail or prose.
  ({String code, String text})? _wrapped(
    String text,
    BiomarkerDefinition? def,
    String code,
    String next,
  ) {
    if (def == null || next.isEmpty || RegExp(r'\d').hasMatch(next)) {
      return null;
    }
    if (_notARow(next)) return null;
    final end = _nameEnd(text, def);
    if (end == 0) return null;
    final name = text.substring(0, end).replaceAll(RegExp(r'[\s:=\-]+$'), '');
    final rest = text.substring(end).trim();
    final joinedName = '$name $next';
    final joined = rest.isEmpty ? joinedName : '$joinedName $rest';
    final other = dictionary.matchCanonicalCode(joinedName);
    if (other != null && other != code) {
      final otherDef = dictionary.getDefinition(other);
      return otherDef != null && _spans(otherDef, name, joinedName)
          ? (code: other, text: joined)
          : null;
    }
    if (other == code &&
        _bracketed.hasMatch(next) &&
        dictionary.matchCanonicalCode(next) == code) {
      return (code: code, text: joined);
    }
    return null;
  }

  /// True when a name of [def] starts in [first] and ends past it in
  /// [joined] (`first` + a space + the next line), compared as the
  /// dictionary compares names.
  static bool _spans(BiomarkerDefinition def, String first, String joined) {
    final boundary = BiomarkerDictionary.cleanKey(first).length;
    final cleaned = BiomarkerDictionary.cleanKey(joined);
    for (final alias in [...def.aliases, def.name]) {
      final key = BiomarkerDictionary.cleanKey(alias);
      if (key.isEmpty) continue;
      final word = RegExp('(?<=^|\\s)${RegExp.escape(key)}(?=\$|\\s)');
      for (final m in word.allMatches(cleaned)) {
        if (m.start < boundary && m.end > boundary + 1) return true;
      }
    }
    return false;
  }

  /// A line holding only a value, with an optional flag ("06", "8.4 H").
  static final _valueOnly = RegExp(
    '^-?($_num)\\s*(?:[HL*]|high|low)?\$',
    caseSensitive: false,
  );
  static final _rangeInRow = RegExp(
    '(?:$_num)\\s*(?:-|to)\\s*(?:$_num)|[<>≤≥]=?\\s*(?:$_num)',
  );

  /// True when [below] is the value of row [text]: the row has its name and
  /// a range or unit but no value, and [below] holds only a value
  /// ("SEDIMENTATION RATE (ESR) 0-14 mm at 1 hr", then "06" a blank line
  /// down; issue 008). Another test's row is never this row's value.
  bool _valueBelow(String text, BiomarkerDefinition? def, String below) {
    if (!_valueOnly.hasMatch(below)) return false;
    if (_parseObservationValues(text, def) != null) return false;
    final rest = text.substring(_nameEnd(text, def));
    return _rangeInRow.hasMatch(rest) || _unitRegex.hasMatch(rest);
  }

  /// The index of the first non-blank line after [i], or null.
  static int? _nextNonBlank(List<String> lines, int i) {
    for (var j = i + 1; j < lines.length; j++) {
      if (lines[j].trim().isNotEmpty) return j;
    }
    return null;
  }

  /// How line [i] of [lines] reads as a result row: its test, the text to
  /// parse and the lines in it; null when it names no test or that test is
  /// already in [done]. One rule for the text loop, the layout rows and the
  /// layout lines fallback (issues 007, 008):
  /// - a name wrapped onto the next non-blank line belongs to the test the
  ///   joined name spells ([_wrapped]), checked before "already read";
  /// - the line after the row may be its value or the same test's own row
  ///   ([_nextRole]), and a row with a range or unit but no value takes a
  ///   value-only line below it, blank lines skipped ([_valueBelow]). With
  ///   [nextValue] false neither is looked at (a table read column by
  ///   column, issue 006).
  _RowPlan? _planRow(
    List<String> lines,
    int i,
    Set<String> done, {
    bool nextValue = true,
  }) {
    final text = lines[i].trim();
    final first = dictionary.matchCanonicalCode(text);
    if (first == null) return null;
    final k = _nextNonBlank(lines, i);
    final wrap = k == null
        ? null
        : _wrapped(
            text,
            dictionary.getDefinition(first),
            first,
            lines[k].trim(),
          );
    final code = wrap?.code ?? first;
    if (done.contains(code)) return null;
    final def = dictionary.getDefinition(code);
    final own = [i, if (wrap != null) k!];
    final rowText = wrap?.text ?? text;
    final n = own.last + 1;
    final next = nextValue && n < lines.length ? lines[n].trim() : null;
    final b = nextValue ? _nextNonBlank(lines, own.last) : null;
    if (b != null && _valueBelow(rowText, def, lines[b].trim())) {
      final value = lines[b].trim();
      return _RowPlan(code, def, '$rowText $value', [...own, b], own.last);
    }
    return switch (_nextRole(rowText, def, code, next)) {
      _Next.join => _RowPlan(code, def, '$rowText $next', [
        ...own,
        n,
      ], own.last),
      _Next.replace => _RowPlan(code, def, next!, [n], n),
      _Next.none => _RowPlan(code, def, rowText, own, own.last),
    };
  }

  /// Extracts clinical facts from an encrypted document (Image or PDF)
  Future<LocalExtractionSummary> extractAndSaveDocument({
    required String docId,
    required List<int> bytes,
    required String mimeType,
    required AppDatabase db,
    required int profileId,
    int? fallbackDate,
  }) async {
    if (mimeType == 'application/pdf') {
      return extractAndSaveFromPdf(
        docId: docId,
        pdfBytes: bytes,
        db: db,
        profileId: profileId,
        fallbackDate: fallbackDate,
      );
    } else {
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/temp_ocr_$docId.jpg');
      await tempFile.writeAsBytes(bytes);
      try {
        return await extractAndSaveFromImage(
          docId: docId,
          imageFile: tempFile,
          db: db,
          profileId: profileId,
          fallbackDate: fallbackDate,
        );
      } finally {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Extracts observations from a PDF document by rasterizing its pages on-device,
  /// passing each page to ML Kit OCR, and persisting the results.
  Future<LocalExtractionSummary> extractAndSaveFromPdf({
    required String docId,
    required List<int> pdfBytes,
    required AppDatabase db,
    required int profileId,
    int? fallbackDate,
  }) async {
    final observations = <ObservationEntry>[];
    final medications = <MedicationEntry>[];
    String? detectedProvider;
    int? detectedReportDate;
    final buffer = StringBuffer();

    try {
      final tempDir = await getTemporaryDirectory();
      int pageNum = 1;

      // Rasterize first 3 pages on-device at 150 DPI
      await for (final page in Printing.raster(Uint8List.fromList(pdfBytes), pages: [0, 1, 2], dpi: 150)) {
        final pngBytes = await page.toPng();
        final tempFile = File('${tempDir.path}/temp_pdf_${docId}_p$pageNum.png');
        await tempFile.writeAsBytes(pngBytes);

        try {
          final summary = await extractAndSaveFromImage(
            docId: docId,
            imageFile: tempFile,
            db: db,
            profileId: profileId,
            fallbackDate: fallbackDate,
          );
          observations.addAll(summary.observations);
          medications.addAll(summary.medications);
          detectedProvider ??= summary.detectedProvider;
          detectedReportDate ??= summary.detectedReportDate;
          buffer.writeln(summary.rawOcrText);
        } finally {
          try {
            await tempFile.delete();
          } catch (_) {}
        }
        pageNum++;
      }
    } catch (e) {
      debugPrint('PDF raster extraction failed, falling back to text: $e');
      String text = '';
      try {
        text = utf8.decode(pdfBytes);
      } catch (_) {
        text = String.fromCharCodes(pdfBytes);
      }
      return extractAndSaveFromText(
        docId: docId,
        rawText: text,
        db: db,
        profileId: profileId,
        fallbackDate: fallbackDate,
      );
    }

    return LocalExtractionSummary(
      detectedProvider: detectedProvider,
      detectedReportDate: detectedReportDate,
      observations: observations,
      medications: medications,
      rawOcrText: buffer.toString(),
    );
  }

  /// Processes an image file with ML Kit OCR, extracts clinical observations,
  /// medications, and provider metadata, and persists them into the database.
  Future<LocalExtractionSummary> extractAndSaveFromImage({
    required String docId,
    required File imageFile,
    required AppDatabase db,
    required int profileId,
    int? fallbackDate,
  }) async {
    final bytes = await imageFile.readAsBytes();
    double imgWidth = 1000.0;
    double imgHeight = 1400.0;

    try {
      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo frameInfo = await codec.getNextFrame();
      imgWidth = frameInfo.image.width.toDouble();
      imgHeight = frameInfo.image.height.toDouble();
    } catch (_) {}

    RecognizedText? recognizedText;
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(imageFile.path);
      recognizedText = await textRecognizer.processImage(inputImage);
      debugPrint('ML Kit OCR processImage succeeded. Blocks: ${recognizedText.blocks.length}, chars: ${recognizedText.text.length}');
    } catch (e, stack) {
      debugPrint('ML Kit recognition failed: $e\n$stack');
    } finally {
      await textRecognizer.close();
    }

    if (recognizedText == null || recognizedText.text.trim().isEmpty) {
      debugPrint('ML Kit recognized 0 characters of text from ${imageFile.path}');
      return const LocalExtractionSummary(
        observations: [],
        medications: [],
        rawOcrText: '',
      );
    }

    final summary = extractFromRecognizedText(
      docId: docId,
      recognizedText: recognizedText,
      imageWidth: imgWidth,
      imageHeight: imgHeight,
      fallbackDate: fallbackDate,
    );

    // Persist observations
    if (summary.observations.isNotEmpty) {
      db.insertObservations(summary.observations, profileId: profileId);
    }

    // Persist medications
    if (summary.medications.isNotEmpty) {
      db.insertMedications(summary.medications, profileId: profileId);
    }

    // Index raw OCR text in FTS5 full-text index
    if (summary.rawOcrText.trim().isNotEmpty) {
      db.insertOcrFts(
        docId: docId,
        profileId: profileId,
        pageNum: 1,
        rawText: summary.rawOcrText,
      );
    }

    // Update document record with detected provider and date
    final existingDoc = db.getDocumentById(docId, profileId: profileId);
    if (existingDoc != null) {
      final updatedDoc = existingDoc.copyWith(
        providerName: summary.detectedProvider ?? existingDoc.providerName,
        reportDate: summary.detectedReportDate ?? existingDoc.reportDate,
        processingStatus: summary.observations.any((o) => o.confidence < 0.85)
            ? ProcessingStatus.needsReview
            : ProcessingStatus.verified,
      );
      db.updateDocument(updatedDoc, profileId: profileId);
    }

    return summary;
  }

  /// Reconstructs 2D horizontal rows from recognized OCR lines to handle multi-column tables
  List<_OcrRow> _reconstructSpatialRows(RecognizedText recognizedText) {
    final allLines = <TextLine>[];
    for (final block in recognizedText.blocks) {
      allLines.addAll(block.lines);
    }
    if (allLines.isEmpty) return [];

    // Sort lines by Y (top to bottom), then by X (left to right)
    allLines.sort((a, b) {
      final yComp = a.boundingBox.top.compareTo(b.boundingBox.top);
      if (yComp != 0) return yComp;
      return a.boundingBox.left.compareTo(b.boundingBox.left);
    });

    final rowClusters = <List<TextLine>>[];

    for (final line in allLines) {
      final lineBox = line.boundingBox;
      final lineCenterY = (lineBox.top + lineBox.bottom) / 2;
      final lineHeight = lineBox.height;

      List<TextLine>? matchedRow;
      double bestDistance = double.infinity;

      for (final row in rowClusters) {
        final rowTop = row.map((l) => l.boundingBox.top).reduce((a, b) => a < b ? a : b);
        final rowBottom = row.map((l) => l.boundingBox.bottom).reduce((a, b) => a > b ? a : b);
        final rowCenterY = (rowTop + rowBottom) / 2;
        final rowAvgHeight = row.map((l) => l.boundingBox.height).reduce((a, b) => a + b) / row.length;
        final allowedTolerance = (lineHeight > rowAvgHeight ? lineHeight : rowAvgHeight) * 0.75;

        final dist = (lineCenterY - rowCenterY).abs();
        if (dist <= allowedTolerance && dist < bestDistance) {
          final overlap = (lineBox.bottom < rowBottom ? lineBox.bottom : rowBottom) -
              (lineBox.top > rowTop ? lineBox.top : rowTop);
          if (overlap > 0 || dist <= 14.0) {
            bestDistance = dist;
            matchedRow = row;
          }
        }
      }

      if (matchedRow != null) {
        matchedRow.add(line);
      } else {
        rowClusters.add([line]);
      }
    }

    final result = <_OcrRow>[];
    for (final cluster in rowClusters) {
      cluster.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      final text = cluster.map((l) => l.text.trim()).where((t) => t.isNotEmpty).join(' ');
      final left = cluster.map((l) => l.boundingBox.left).reduce((a, b) => a < b ? a : b);
      final top = cluster.map((l) => l.boundingBox.top).reduce((a, b) => a < b ? a : b);
      final right = cluster.map((l) => l.boundingBox.right).reduce((a, b) => a > b ? a : b);
      final bottom = cluster.map((l) => l.boundingBox.bottom).reduce((a, b) => a > b ? a : b);

      result.add(_OcrRow(
        lines: cluster,
        boundingBox: Rect.fromLTRB(left, top, right, bottom),
        text: text,
      ));
    }

    result.sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));
    return result;
  }

  /// Parses recognized OCR text blocks and lines into structured observations and metadata
  LocalExtractionSummary extractFromRecognizedText({
    required String docId,
    required RecognizedText recognizedText,
    required double imageWidth,
    required double imageHeight,
    int? fallbackDate,
    bool printedOnly = false,
  }) {
    final fullText = recognizedText.text;
    final detectedProvider = _extractProviderName(recognizedText);
    final detectedDate =
        _extractReportDate(fullText) ??
        fallbackDate ??
        DateTime.now().millisecondsSinceEpoch;

    final observations = <ObservationEntry>[];
    final processedCanonicalCodes = <String>{};

    // 1. Reconstruct spatial 2D horizontal rows to handle multi-column lab tables
    final spatialRows = _reconstructSpatialRows(recognizedText);
    final rowTexts = [for (final r in spatialRows) r.text];

    for (int i = 0; i < spatialRows.length; i++) {
      final row = spatialRows[i];
      final rowText = row.text.trim();
      if (rowText.length < 3) continue;
      if (_notARow(rowText)) continue;

      final plan = _planRow(rowTexts, i, processedCanonicalCodes);
      if (plan != null) {
        final obs = _extractLayoutObservation(
          docId: docId,
          plan: plan,
          boxes: [for (final u in plan.lines) spatialRows[u].boundingBox],
          fullOcrText: fullText,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
          reportDate: detectedDate,
          printedOnly: printedOnly,
        );
        if (obs != null) {
          observations.add(obs);
          processedCanonicalCodes.add(plan.code);
          // Rows read as part of this one (a header's own row, the rest of
          // a wrapped name) are not read again as generic rows.
          i = plan.lastOwn;
          continue;
        }
      }

      // Generic lab test pattern match on the reconstructed row: [Test Name] :? [Number] [Unit] [Range?]
      final genericObs = _extractGenericTestRow(
        docId: docId,
        row: row,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        reportDate: detectedDate,
        fullOcrText: fullText,
      );

      if (genericObs != null &&
          !processedCanonicalCodes.contains(genericObs.canonicalCode)) {
        observations.add(genericObs);
        processedCanonicalCodes.add(genericObs.canonicalCode);
      }
    }

    // Fallback: If 0 observations extracted via rows, also scan raw individual lines
    if (observations.isEmpty) {
      final allLines = <TextLine>[];
      for (final block in recognizedText.blocks) {
        allLines.addAll(block.lines);
      }
      final lineTexts = [for (final l in allLines) l.text];
      for (int i = 0; i < allLines.length; i++) {
        final line = allLines[i];
        final lineText = line.text.trim();
        if (lineText.length < 3) continue;
        if (_notARow(lineText)) continue;

        final plan = _planRow(lineTexts, i, processedCanonicalCodes);
        if (plan != null) {
          final obs = _extractLayoutObservation(
            docId: docId,
            plan: plan,
            boxes: [for (final u in plan.lines) allLines[u].boundingBox],
            fullOcrText: fullText,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            reportDate: detectedDate,
            printedOnly: printedOnly,
          );
          if (obs != null) {
            observations.add(obs);
            processedCanonicalCodes.add(plan.code);
            i = plan.lastOwn;
            continue;
          }
        }

        final genericObs = _extractGenericTestLine(
          docId: docId,
          line: line,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
          reportDate: detectedDate,
          fullOcrText: fullText,
        );

        if (genericObs != null &&
            !processedCanonicalCodes.contains(genericObs.canonicalCode)) {
          observations.add(genericObs);
          processedCanonicalCodes.add(genericObs.canonicalCode);
        }
      }
    }

    // 3. Extract medications mentioned in the text
    final medications = _extractMedications(
      docId: docId,
      fullText: fullText,
      reportDate: detectedDate,
    );

    debugPrint('LocalDocumentExtractor: extracted ${observations.length} observations, ${medications.length} meds from doc $docId');

    return LocalExtractionSummary(
      detectedProvider: detectedProvider,
      detectedReportDate: detectedDate,
      observations: observations,
      medications: medications,
      rawOcrText: fullText,
    );
  }

  /// Extracts observations from raw text string (for PDF or text document import)
  Future<LocalExtractionSummary> extractAndSaveFromText({
    required String docId,
    required String rawText,
    required AppDatabase db,
    required int profileId,
    int? fallbackDate,
  }) async {
    final summary = extractFromText(
      docId: docId,
      rawText: rawText,
      fallbackDate: fallbackDate,
    );
    final observations = summary.observations;
    final medications = summary.medications;

    if (observations.isNotEmpty) {
      db.insertObservations(observations, profileId: profileId);
    }
    if (medications.isNotEmpty) {
      db.insertMedications(medications, profileId: profileId);
    }

    // Index raw text in FTS5 full-text index
    if (rawText.trim().isNotEmpty) {
      db.insertOcrFts(
        docId: docId,
        profileId: profileId,
        pageNum: 1,
        rawText: rawText,
      );
    }

    final existingDoc = db.getDocumentById(docId, profileId: profileId);
    if (existingDoc != null) {
      final updatedDoc = existingDoc.copyWith(
        providerName: summary.detectedProvider ?? existingDoc.providerName,
        reportDate: summary.detectedReportDate,
        processingStatus: ProcessingStatus.verified,
      );
      db.updateDocument(updatedDoc, profileId: profileId);
    }

    return summary;
  }

  /// Extracts observations and medications from plain text without touching
  /// the database (used to pre-fill the review screen on everyday phones).
  /// With [printedOnly], a row's unit and range are only what is printed on
  /// it, never the dictionary's.
  LocalExtractionSummary extractFromText({
    required String docId,
    required String rawText,
    int? fallbackDate,
    bool printedOnly = false,
  }) {
    final detectedProvider = _extractProviderFromText(rawText);
    final detectedDate =
        _extractReportDate(rawText) ??
        fallbackDate ??
        DateTime.now().millisecondsSinceEpoch;

    final observations = <ObservationEntry>[];
    final processedCanonicalCodes = <String>{};
    final lines = rawText.split('\n');

    for (int i = 0; i < lines.length; i++) {
      final lineText = lines[i].trim();
      if (lineText.length < 3) continue;
      if (_notARow(lineText)) continue;

      // Under another test name with no value, this is a table read column
      // by column: the next line is that table's first value, not this
      // test's (issue 006). `_pairColumns` handles it.
      final plan = _planRow(
        lines,
        i,
        processedCanonicalCodes,
        nextValue: !_isBareName(lines, i - 1),
      );
      if (plan == null) continue;
      final obs = _parseObservationFromTextLine(
        docId: docId,
        canonicalCode: plan.code,
        def: plan.def,
        lineText: plan.text,
        fullOcrText: rawText,
        reportDate: detectedDate,
        printedOnly: printedOnly,
      );
      if (obs != null) {
        observations.add(obs);
        processedCanonicalCodes.add(plan.code);
      }
    }

    // Tables read column by column: all names, then all values (issue 006).
    for (final obs in _pairColumns(
      lines,
      docId: docId,
      fullText: rawText,
      reportDate: detectedDate,
      printedOnly: printedOnly,
    )) {
      if (processedCanonicalCodes.add(obs.canonicalCode)) observations.add(obs);
    }

    final medications = _extractMedications(
      docId: docId,
      fullText: rawText,
      reportDate: detectedDate,
    );

    return LocalExtractionSummary(
      detectedProvider: detectedProvider,
      detectedReportDate: detectedDate,
      observations: observations,
      medications: medications,
      rawOcrText: rawText,
    );
  }

  /// True when line [i] is a test name with no value after it.
  bool _isBareName(List<String> lines, int i) {
    if (i < 0 || i >= lines.length) return false;
    final code = dictionary.matchCanonicalCode(lines[i].trim());
    return code != null &&
        !_hasValueAfterName(lines[i].trim(), dictionary.getDefinition(code));
  }

  /// Pairs a table that OCR read column by column: a run of at least two
  /// test names with no value, then (after at most two header lines)
  /// exactly as many value-only lines, then optionally as many unit lines
  /// and as many range lines. Anything less regular is left alone, so a
  /// wrong pairing needs the counts to line up by accident (issue 006).
  List<ObservationEntry> _pairColumns(
    List<String> rawLines, {
    required String docId,
    required String fullText,
    required int reportDate,
    required bool printedOnly,
  }) {
    final lines = [for (final l in rawLines) l.trim()];
    final valueOnly = _valueOnly;
    final rangeOnly = RegExp(
      '^(?:($_num)\\s*(?:-|to)\\s*($_num)|(?:<=|>=|<|>)\\s*($_num))\$',
    );
    bool unitOnly(String l) {
      final m = _unitRegex.firstMatch(l);
      return m != null && m.start == 0 && m.end == l.length;
    }

    final out = <ObservationEntry>[];
    var i = 0;
    while (i < lines.length) {
      final names = <(String, String)>[];
      var j = i;
      while (j < lines.length) {
        final code = dictionary.matchCanonicalCode(lines[j]);
        if (code == null ||
            _hasValueAfterName(lines[j], dictionary.getDefinition(code))) {
          break;
        }
        names.add((lines[j], code));
        j++;
      }
      final n = names.length;
      if (n < 2) {
        i = j > i ? j : i + 1;
        continue;
      }

      // Start of exactly n consecutive [isItem] lines within two lines of
      // [from], or null.
      int? block(int from, bool Function(String) isItem) {
        for (var start = from; start <= from + 2; start++) {
          if (start + n > lines.length) return null;
          final items = lines.sublist(start, start + n);
          if (items.every(isItem) &&
              (start + n == lines.length || !isItem(lines[start + n]))) {
            return start;
          }
          if (start < lines.length && isItem(lines[start])) return null;
        }
        return null;
      }

      final values = block(j, valueOnly.hasMatch);
      if (values == null) {
        i = j;
        continue;
      }
      var end = values + n;
      final units = block(end, unitOnly);
      if (units != null) end = units + n;
      final ranges = block(end, rangeOnly.hasMatch);
      if (ranges != null) end = ranges + n;

      for (var k = 0; k < n; k++) {
        final (name, code) = names[k];
        final row = [
          name,
          lines[values + k],
          if (units != null) lines[units + k],
          if (ranges != null) lines[ranges + k],
        ].join(' ');
        final obs = _parseObservationFromTextLine(
          docId: docId,
          canonicalCode: code,
          def: dictionary.getDefinition(code),
          lineText: row,
          fullOcrText: fullText,
          reportDate: reportDate,
          printedOnly: printedOnly,
        );
        if (obs != null) out.add(obs);
      }
      i = end;
    }
    return out;
  }

  /// A row read on the layout path (ML Kit rows or lines) from [plan], with
  /// a bounding box around every row or line in it ([boxes]).
  ObservationEntry? _extractLayoutObservation({
    required String docId,
    required _RowPlan plan,
    required List<Rect> boxes,
    required String fullOcrText,
    required double imageWidth,
    required double imageHeight,
    required int reportDate,
    required bool printedOnly,
  }) {
    final def = plan.def;
    final parsed = _parseObservationValues(plan.text, def);
    if (parsed == null) return null;
    final f = _filled(parsed, def, printedOnly);

    final tokenVerify = OcrTokenVerifier.verifyNumericToken(
      valueNumeric: parsed.valueNumeric,
      valueText: parsed.printedValue,
      rawOcrText: fullOcrText,
      originalConfidence: 0.95,
    );

    final box = boxes.reduce((a, b) => a.expandToInclude(b));
    final normalizedBbox = [
      (box.left / imageWidth).clamp(0.0, 1.0),
      (box.top / imageHeight).clamp(0.0, 1.0),
      (box.right / imageWidth).clamp(0.0, 1.0),
      (box.bottom / imageHeight).clamp(0.0, 1.0),
    ];

    return ObservationEntry(
      id: _uuid.v4(),
      docId: docId,
      canonicalCode: plan.code,
      rawTestName: parsed.rawTestName.isNotEmpty
          ? parsed.rawTestName
          : (def?.name ?? plan.code),
      valueNumeric: parsed.valueNumeric,
      valueText: parsed.valueText,
      unit: f.unit ?? '',
      refRangeLow: f.low,
      refRangeHigh: f.high,
      refRangeRaw: parsed.refRangeRaw,
      abnormalFlag: dictionary.computeAbnormalFlag(
        value: parsed.valueNumeric,
        refLow: f.low,
        refHigh: f.high,
      ),
      observedAt: reportDate,
      pageNum: 1,
      bboxJson: jsonEncode(normalizedBbox),
      confidence: _confidence(tokenVerify.adjustedConfidence, parsed),
      isUserVerified: false,
    );
  }

  ObservationEntry? _extractGenericTestRow({
    required String docId,
    required _OcrRow row,
    required double imageWidth,
    required double imageHeight,
    required int reportDate,
    required String fullOcrText,
  }) {
    final text = row.text.trim();
    final genericRegex = RegExp(
      '^([A-Za-z\\s\\(\\)\\/\\-\\+]{3,35})\\s*[:=\\-]?\\s*($_num)\\s*'
      r'([A-Za-zµμ\%\/\^0-9]+)?(?:\s+(.+))?$',
    );
    final match = genericRegex.firstMatch(text);
    if (match == null) return null;

    final rawName = match.group(1)!.trim();
    final lowerName = rawName.toLowerCase();
    if (lowerName.contains('page') ||
        lowerName.contains('date') ||
        lowerName.contains('phone') ||
        lowerName.contains('test name') ||
        lowerName.contains('investigation') ||
        lowerName.contains('reference') ||
        lowerName.contains('result')) {
      return null;
    }

    final valNumeric = _parseNum(match.group(2)!);
    if (valNumeric == null) return null;
    final valText = PrintedNumber.withDecimalPoints(match.group(2)!);

    final rawUnit = match.group(3);
    final rawRange = match.group(4) == null
        ? null
        : PrintedNumber.withDecimalPoints(match.group(4)!);

    final canonical = rawName.toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '_',
    );
    final parsedRange = dictionary.parseReferenceRange(rawRange);

    final normalizedBbox = [
      (row.boundingBox.left / imageWidth).clamp(0.0, 1.0),
      (row.boundingBox.top / imageHeight).clamp(0.0, 1.0),
      (row.boundingBox.right / imageWidth).clamp(0.0, 1.0),
      (row.boundingBox.bottom / imageHeight).clamp(0.0, 1.0),
    ];

    return ObservationEntry(
      id: _uuid.v4(),
      docId: docId,
      canonicalCode: canonical,
      rawTestName: rawName,
      valueNumeric: valNumeric,
      valueText: valText,
      unit: dictionary.standardizeUnit(rawUnit),
      refRangeLow: parsedRange.low,
      refRangeHigh: parsedRange.high,
      refRangeRaw: rawRange,
      abnormalFlag: dictionary.computeAbnormalFlag(
        value: valNumeric,
        refLow: parsedRange.low,
        refHigh: parsedRange.high,
      ),
      observedAt: reportDate,
      pageNum: 1,
      bboxJson: jsonEncode(normalizedBbox),
      confidence: 0.88,
      isUserVerified: false,
    );
  }

  ObservationEntry? _extractGenericTestLine({
    required String docId,
    required TextLine line,
    required double imageWidth,
    required double imageHeight,
    required int reportDate,
    required String fullOcrText,
  }) {
    final text = line.text.trim();
    // Match line pattern: [Test Name with letters] [:=-]? [Number] [Unit] [Range?]
    final genericRegex = RegExp(
      '^([A-Za-z\\s\\(\\)\\/\\-\\+]{3,35})\\s*[:=\\-]?\\s*($_num)\\s*'
      r'([A-Za-zµμ\%\/\^0-9]+)?(?:\s+(.+))?$',
    );
    final match = genericRegex.firstMatch(text);
    if (match == null) return null;

    final rawName = match.group(1)!.trim();
    // Exclude header rows or noise words
    final lowerName = rawName.toLowerCase();
    if (lowerName.contains('page') ||
        lowerName.contains('date') ||
        lowerName.contains('phone') ||
        lowerName.contains('test name') ||
        lowerName.contains('investigation') ||
        lowerName.contains('reference') ||
        lowerName.contains('result')) {
      return null;
    }

    final valNumeric = _parseNum(match.group(2)!);
    if (valNumeric == null) return null;
    final valText = PrintedNumber.withDecimalPoints(match.group(2)!);

    final rawUnit = match.group(3);
    final rawRange = match.group(4) == null
        ? null
        : PrintedNumber.withDecimalPoints(match.group(4)!);

    final canonical = rawName.toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '_',
    );
    final parsedRange = dictionary.parseReferenceRange(rawRange);

    final normalizedBbox = [
      (line.boundingBox.left / imageWidth).clamp(0.0, 1.0),
      (line.boundingBox.top / imageHeight).clamp(0.0, 1.0),
      (line.boundingBox.right / imageWidth).clamp(0.0, 1.0),
      (line.boundingBox.bottom / imageHeight).clamp(0.0, 1.0),
    ];

    return ObservationEntry(
      id: _uuid.v4(),
      docId: docId,
      canonicalCode: canonical,
      rawTestName: rawName,
      valueNumeric: valNumeric,
      valueText: valText,
      unit: dictionary.standardizeUnit(rawUnit),
      refRangeLow: parsedRange.low,
      refRangeHigh: parsedRange.high,
      refRangeRaw: rawRange,
      abnormalFlag: dictionary.computeAbnormalFlag(
        value: valNumeric,
        refLow: parsedRange.low,
        refHigh: parsedRange.high,
      ),
      observedAt: reportDate,
      pageNum: 1,
      bboxJson: jsonEncode(normalizedBbox),
      confidence: 0.88,
      isUserVerified: false,
    );
  }

  ObservationEntry? _parseObservationFromTextLine({
    required String docId,
    required String canonicalCode,
    required BiomarkerDefinition? def,
    required String lineText,
    required String fullOcrText,
    required int reportDate,
    bool printedOnly = false,
  }) {
    final parsed = _parseObservationValues(lineText, def);
    if (parsed == null) return null;
    final f = _filled(parsed, def, printedOnly);

    return ObservationEntry(
      id: _uuid.v4(),
      docId: docId,
      canonicalCode: canonicalCode,
      rawTestName: parsed.rawTestName.isNotEmpty
          ? parsed.rawTestName
          : (def?.name ?? canonicalCode),
      valueNumeric: parsed.valueNumeric,
      valueText: parsed.valueText,
      unit: f.unit,
      refRangeLow: f.low,
      refRangeHigh: f.high,
      refRangeRaw: parsed.refRangeRaw,
      abnormalFlag: dictionary.computeAbnormalFlag(
        value: parsed.valueNumeric,
        refLow: f.low,
        refHigh: f.high,
      ),
      observedAt: reportDate,
      pageNum: 1,
      bboxJson: '[0.1, 0.2, 0.9, 0.25]',
      confidence: _confidence(0.92, parsed),
      isUserVerified: false,
    );
  }

  _ParsedLineValues? _parseObservationValues(
    String text,
    BiomarkerDefinition? def,
  ) {
    // 0. Determine where the test name ends so numbers in the name (e.g. HbA1c, Vit B12, T3, 25-OH)
    // are not mistakenly parsed as the numeric test result.
    final testNameEnd = _nameEnd(text, def);

    // Trim separators from the ends only: a hyphen inside the name is part
    // of it ("Non-HDL Cholesterol", "RDW-SD"; D-044, issue 006).
    final rawName = testNameEnd > 0
        ? _dropLeadingJunk(
            text
                .substring(0, testNameEnd)
                .replaceAll(RegExp(r'^[\s:=\-\*]+|[\s:=\-\*]+$'), ''),
            def,
          )
        : '';

    final valueAndRangeText = testNameEnd > 0
        ? text.substring(testNameEnd)
        : text;

    // 1. Detect Reference Range in valueAndRangeText if present.
    // Interpretation bands are not the range: a row that prints only bands
    // has no printed range (issue 007). Nor are age bands (issue 008).
    final rangeRegex = RegExp('($_num)\\s*(?:-|to)\\s*($_num)');
    final ltRegex = RegExp('(?:<|<=)\\s*($_num)');
    final gtRegex = RegExp('(?:>|>=)\\s*($_num)');

    final bands = <Match>[];
    Match? firstRange(RegExp re) {
      Match? found;
      for (final m in re.allMatches(valueAndRangeText)) {
        if (_isBand(valueAndRangeText, m) ||
            _isAgeBand(valueAndRangeText, m)) {
          bands.add(m);
        } else {
          found ??= m;
        }
      }
      return found;
    }

    final rangeMatch = firstRange(rangeRegex);
    final ltMatch = firstRange(ltRegex);
    final gtMatch = firstRange(gtRegex);

    int rangeStart = -1;
    int rangeEnd = -1;
    double? refLow;
    double? refHigh;
    String? refRaw;

    if (rangeMatch != null) {
      final upTo = _upToBefore.firstMatch(
        valueAndRangeText.substring(0, rangeMatch.start),
      );
      rangeStart = upTo?.start ?? rangeMatch.start;
      rangeEnd = rangeMatch.end;
      refLow = upTo != null ? 0.0 : _parseNum(rangeMatch.group(1)!);
      refHigh = _parseNum(rangeMatch.group(2)!);
      refRaw = PrintedNumber.withDecimalPoints(
        valueAndRangeText.substring(rangeStart, rangeEnd),
      );
    } else if (ltMatch != null) {
      rangeStart = ltMatch.start;
      rangeEnd = ltMatch.end;
      refLow = 0.0;
      refHigh = _parseNum(ltMatch.group(1)!);
      refRaw = PrintedNumber.withDecimalPoints(ltMatch.group(0)!);
    } else if (gtMatch != null) {
      rangeStart = gtMatch.start;
      rangeEnd = gtMatch.end;
      refLow = _parseNum(gtMatch.group(1)!);
      refHigh = null;
      refRaw = PrintedNumber.withDecimalPoints(gtMatch.group(0)!);
    }

    // 2. The value: the first number outside the range, the bands and the
    // units ("10^6/µL" holds digits), and not glued to a word ("7d").
    final units = _unitRegex.allMatches(valueAndRangeText).toList();
    final skip = [
      if (rangeStart != -1) (rangeStart, rangeEnd),
      for (final b in bands) (b.start, b.end),
      for (final u in units) (u.start, u.end),
    ];
    Match? valueMatch;
    for (final numMatch in _numRegex.allMatches(valueAndRangeText)) {
      if (skip.any((r) => numMatch.start >= r.$1 && numMatch.end <= r.$2)) {
        continue;
      }
      if (_gluedToWord(valueAndRangeText, numMatch.end)) continue;
      valueMatch = numMatch;
      break;
    }

    if (valueMatch == null) return null;

    // A minus sign right before the value is part of it unless it is a
    // range separator: it follows the start, a space or ':', not a digit
    // or a letter (issue 007).
    final valueStart = (testNameEnd > 0 ? testNameEnd : 0) + valueMatch.start;
    final negative =
        valueStart >= 1 &&
        text[valueStart - 1] == '-' &&
        (valueStart == 1 || ' \t:'.contains(text[valueStart - 2]));
    final printedValue = '${negative ? '-' : ''}${valueMatch.group(1)!}';
    final valNumeric = _parseNum(printedValue);
    if (valNumeric == null) return null;
    // Shown and saved with a decimal point: the report prints one and OCR
    // misread it (issue 008).
    final valText = PrintedNumber.withDecimalPoints(printedValue);

    // 3. Extract Unit if present. "Ratio" before the value is the end of
    // the test's name ("BUN / Creatinine Ratio 3.07"), not its unit.
    final valueAt = valueMatch.start;
    final unitMatch = units
        .where(
          (u) => u.start > valueAt || u.group(1)!.toLowerCase() != 'ratio',
        )
        .firstOrNull;

    // Two or more bare numbers between the name and the unit or range: a
    // stray digit ("MCHC 3 328 %") or a previous result. The first is kept,
    // as layouts with "result, previous result" need, but the row is marked
    // so the review screen asks for a check (issue 007).
    var end = -1;
    for (final e in [
      rangeStart,
      unitMatch?.start ?? -1,
      for (final b in bands) b.start,
    ]) {
      if (e > valueMatch.start && (end == -1 || e < end)) end = e;
    }
    final ambiguous =
        end != -1 &&
        _bareNumRegex
                .allMatches(valueAndRangeText.substring(valueMatch.start, end))
                .length >=
            2;
    // Empty when none is read; the callers fill in the dictionary's.
    final standardizedUnit = unitMatch != null
        ? dictionary.standardizeUnit(unitMatch.group(1))
        : '';

    return _ParsedLineValues(
      rawTestName: rawName.isNotEmpty ? rawName : (def?.name ?? ''),
      valueNumeric: valNumeric,
      valueText: valText,
      printedValue: printedValue,
      unit: standardizedUnit,
      refLow: refLow,
      refHigh: refHigh,
      refRangeRaw: refRaw,
      ambiguous: ambiguous,
    );
  }

  String? _extractProviderName(RecognizedText recognized) {
    // Check first 10 lines
    final firstLines = recognized.blocks
        .expand((b) => b.lines)
        .take(12)
        .map((l) => l.text)
        .toList();
    final combined = firstLines.join(' ');
    return _extractProviderFromText(combined);
  }

  String? _extractProviderFromText(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('dr lal') ||
        lower.contains('dr. lal') ||
        lower.contains('lal pathlabs')) {
      return 'Dr. Lal PathLabs';
    }
    if (lower.contains('apollo')) {
      return 'Apollo Diagnostics';
    }
    if (lower.contains('srl') || lower.contains('agilus')) {
      return 'SRL Diagnostics';
    }
    if (lower.contains('metropolis')) {
      return 'Metropolis Healthcare';
    }
    if (lower.contains('thyrocare')) {
      return 'Thyrocare Technologies';
    }
    if (lower.contains('suburban')) {
      return 'Suburban Diagnostics';
    }
    if (lower.contains('max healthcare') || lower.contains('max lab')) {
      return 'Max Healthcare';
    }
    if (lower.contains('fortis')) {
      return 'Fortis Healthcare';
    }
    if (lower.contains('quest')) {
      return 'Quest Diagnostics';
    }

    // Generic match for hospital / pathology / lab in lines
    final lines = text.split('\n');
    for (final line in lines.take(8)) {
      final l = line.toLowerCase();
      if (l.contains('pathology') ||
          l.contains('diagnostic') ||
          l.contains('laboratory') ||
          l.contains('clinical lab') ||
          l.contains('hospital') ||
          l.contains('medical centre') ||
          l.contains('medical center')) {
        return line.trim();
      }
    }

    return null;
  }

  int? _extractReportDate(String text) {
    // Pattern 1: dd/MM/yyyy or dd-MM-yyyy or dd.MM.yyyy
    final d1 = RegExp(
      r'\b([0-3]?[0-9])[\/\-\.]([0-1]?[0-9])[\/\-\.](20\d\d)\b',
    );
    final m1 = d1.firstMatch(text);
    if (m1 != null) {
      final day = int.tryParse(m1.group(1)!);
      final month = int.tryParse(m1.group(2)!);
      final year = int.tryParse(m1.group(3)!);
      if (day != null &&
          month != null &&
          year != null &&
          month >= 1 &&
          month <= 12 &&
          day >= 1 &&
          day <= 31) {
        return DateTime(year, month, day).millisecondsSinceEpoch;
      }
    }

    // Pattern 2: 15 Jan 2026 or 15 January 2026
    final d2 = RegExp(
      r'\b([0-3]?[0-9])\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+(20\d\d)\b',
      caseSensitive: false,
    );
    final m2 = d2.firstMatch(text);
    if (m2 != null) {
      final day = int.tryParse(m2.group(1)!);
      final monthStr = m2.group(2)!.toLowerCase();
      final year = int.tryParse(m2.group(3)!);
      final months = {
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'aug': 8,
        'sep': 9,
        'oct': 10,
        'nov': 11,
        'dec': 12,
      };
      final month = months[monthStr];
      if (day != null && month != null && year != null) {
        return DateTime(year, month, day).millisecondsSinceEpoch;
      }
    }

    return null;
  }

  List<MedicationEntry> _extractMedications({
    required String docId,
    required String fullText,
    required int reportDate,
  }) {
    final meds = <MedicationEntry>[];
    final knownMeds = [
      'Metformin',
      'Glimepiride',
      'Gliclazide',
      'Sitagliptin',
      'Vildagliptin',
      'Dapagliflozin',
      'Empagliflozin',
      'Atorvastatin',
      'Rosuvastatin',
      'Telmisartan',
      'Amlodipine',
      'Losartan',
      'Ramipril',
      'Metoprolol',
      'Thyronorm',
      'Eltroxin',
      'Levothyroxine',
      'Pantoprazole',
      'Omeprazole',
      'Aspirin',
      'EcoSprin',
      'Clopidogrel',
    ];

    final lower = fullText.toLowerCase();
    for (final med in knownMeds) {
      if (lower.contains(med.toLowerCase())) {
        // Try to match dosage
        final dosageRegex = RegExp(
          '${RegExp.escape(med)}\\s*[:=-]?\\s*([0-9]+\\s*(?:mg|mcg|g))',
          caseSensitive: false,
        );
        final match = dosageRegex.firstMatch(fullText);
        final dosage = match?.group(1);

        meds.add(
          MedicationEntry(
            id: _uuid.v4(),
            docId: docId,
            drugNameRaw: med,
            genericName: med,
            dosage: dosage,
            prescribedAt: reportDate,
            pageNum: 1,
            bboxJson: '[0.1, 0.7, 0.9, 0.75]',
            confidence: 0.90,
          ),
        );
      }
    }

    return meds;
  }
}

class _ParsedLineValues {
  final String rawTestName;
  final double valueNumeric;
  final String valueText;

  /// The value as printed (`0,17` where [valueText] is `0.17`), for the
  /// check that it is in the OCR text.
  final String printedValue;
  final String unit;
  final double? refLow;
  final double? refHigh;
  final String? refRangeRaw;

  /// Two or more bare numbers before the unit or range; the first was taken.
  final bool ambiguous;

  const _ParsedLineValues({
    required this.rawTestName,
    required this.valueNumeric,
    required this.valueText,
    required this.printedValue,
    required this.unit,
    this.refLow,
    this.refHigh,
    this.refRangeRaw,
    this.ambiguous = false,
  });
}

/// See `LocalDocumentExtractor._nextRole`.
enum _Next { join, replace, none }

/// See `LocalDocumentExtractor._planRow`.
class _RowPlan {
  final String code;
  final BiomarkerDefinition? def;

  /// The text to parse: the row, with the rest of a wrapped name and the
  /// value line joined in.
  final String text;

  /// Every line in [text], for the bounding box.
  final List<int> lines;

  /// The last line that belongs to this row (not its value line): the
  /// layout loops go on after it.
  final int lastOwn;

  const _RowPlan(this.code, this.def, this.text, this.lines, this.lastOwn);
}
