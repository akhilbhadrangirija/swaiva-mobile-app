// ignore_for_file: avoid_print
//
// Runs the on-device text extractor against report files on this machine.
// Not part of `flutter test` (it lives in tool/); run it by path:
//
//   SWAIVA_REPORT=~/reports/cbc.pdf flutter test tool/extract_report_test.dart
//   SWAIVA_REPORT=~/reports/ flutter test tool/extract_report_test.dart
//
// SWAIVA_REPORT: a file or a folder (comma-separated for several). Takes
// .pdf, .txt, images (.jpg .jpeg .png .webp .tif .tiff) and .svg files
// that wrap a picture (the largest embedded PNG or JPEG is read).
// SWAIVA_REPORT_TEXT=1 also prints the text the extractor read.
// SWAIVA_REPORT_SAVE=<dir> writes each text as <dir>/<name>.txt (handy for
// a real/ benchmark fixture; de-identify it first, see that README).
//
// Text comes from `pdftotext -layout` (PDFs with a text layer) or
// `tesseract` (photos, scans and PDFs without text; pages via `pdftoppm`;
// images are upscaled 2x in greyscale with `magick` when it is installed).
// Tesseract text is close to ML Kit's but not identical, and ML Kit's
// layout pass (`extractFromRecognizedText`) runs only on a phone, so this
// measures the OCR-text path (`OnDeviceDrafts.fromText`), not the full
// phone pipeline. Nothing is saved or sent anywhere.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_document_extractor.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/extraction/domain/on_device_drafts.dart';

const _images = {'.jpg', '.jpeg', '.png', '.webp', '.tif', '.tiff'};

void main() {
  final spec = Platform.environment['SWAIVA_REPORT'] ?? '';
  final showText = Platform.environment['SWAIVA_REPORT_TEXT'] == '1';
  final saveDir = Platform.environment['SWAIVA_REPORT_SAVE'];

  test('extract reports from SWAIVA_REPORT', () async {
    if (spec.trim().isEmpty) {
      print(
        'Set SWAIVA_REPORT to a file or folder. See the header of '
        'tool/extract_report_test.dart.',
      );
      return;
    }
    final files = _collect(spec);
    if (files.isEmpty) {
      print('No .pdf, .txt or image files found in: $spec');
      return;
    }
    final dict = BiomarkerDictionary.fromJsonString(
      File('assets/data/biomarker_dictionary.json').readAsStringSync(),
    );
    final extractor = LocalDocumentExtractor(dictionary: dict);
    final tmp = await Directory.systemTemp.createTemp('swaiva_extract_');
    final savedStems = <String>{};
    try {
      for (final f in files) {
        final name = f.uri.pathSegments.last;
        print('\n=== $name ${'=' * (60 - name.length).clamp(3, 60)}');
        final (text, via) = await _textOf(f, tmp);
        if (text == null) {
          print('  skipped: $via');
          continue;
        }
        print('  text: $via, ${text.length} chars');
        if (saveDir != null) {
          // 12.jpg and 12.jpeg must not overwrite each other.
          final stem = _stem(name);
          final file = savedStems.add(stem) ? stem : name.replaceAll('.', '_');
          final out = File('$saveDir/$file.txt')
            ..createSync(recursive: true)
            ..writeAsStringSync(text);
          print('  saved text: ${out.path}');
        }
        if (showText) print('--- text ---\n$text\n--- end ---');

        final summary = extractor.extractFromText(
          docId: 'cli',
          rawText: text,
          fallbackDate: 0,
        );
        final date = summary.detectedReportDate == 0
            ? 'not found'
            : DateTime.fromMillisecondsSinceEpoch(summary.detectedReportDate!)
                  .toIso8601String()
                  .substring(0, 10);
        final rows = OnDeviceDrafts.fromText(text, extractor);
        print('  report date: $date');
        print('  rows: ${rows.length}');
        if (rows.isEmpty) continue;
        final w = rows
            .map((r) => r.testName.length)
            .reduce((a, b) => a > b ? a : b);
        for (final r in rows) {
          print(
            '  ${r.testName.padRight(w)}  ${r.valueText.padLeft(8)}  '
            '${r.unit.padRight(12)}  ${r.refText}',
          );
        }
      }
    } finally {
      tmp.deleteSync(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}

List<File> _collect(String spec) {
  final out = <File>[];
  for (var p in spec.split(',')) {
    p = p.trim();
    if (p.isEmpty) continue;
    if (p.startsWith('~/')) {
      p = '${Platform.environment['HOME']}${p.substring(1)}';
    }
    final type = FileSystemEntity.typeSync(p);
    if (type == FileSystemEntityType.directory) {
      final found =
          Directory(p)
              .listSync()
              .whereType<File>()
              .where((f) => _supported(f.path))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      out.addAll(found);
    } else if (type == FileSystemEntityType.file && _supported(p)) {
      out.add(File(p));
    } else {
      print('Not found or not supported: $p');
    }
  }
  return out;
}

bool _supported(String path) {
  final e = _ext(path);
  return e == '.pdf' || e == '.txt' || e == '.svg' || _images.contains(e);
}

String _ext(String path) {
  final dot = path.lastIndexOf('.');
  return dot < 0 ? '' : path.substring(dot).toLowerCase();
}

String _stem(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? name : name.substring(0, dot);
}

/// The report's text and how it was read, or (null, reason) when it can't be.
Future<(String?, String)> _textOf(File f, Directory tmp) async {
  final ext = _ext(f.path);
  if (ext == '.txt') return (f.readAsStringSync(), 'text file');
  if (_images.contains(ext)) {
    final t = await _tesseract(f.path);
    return t == null ? (null, _noTesseract) : (t, 'tesseract');
  }
  if (ext == '.svg') {
    final picture = _svgPicture(f, tmp);
    if (picture == null) return (null, 'SVG has no embedded PNG or JPEG');
    final t = await _tesseract(picture.path);
    return t == null
        ? (null, _noTesseract)
        : (t, 'tesseract (picture inside the SVG)');
  }
  // PDF: text layer first, OCR of the first three pages if it has none.
  final pdf = await Process.run('pdftotext', ['-layout', f.path, '-']);
  if (pdf.exitCode == 0 && (pdf.stdout as String).trim().length > 40) {
    return (pdf.stdout as String, 'pdftotext -layout');
  }
  if (!await _has('tesseract')) {
    return (null, 'PDF has no text layer; $_noTesseract');
  }
  final prefix = '${tmp.path}/${_stem(f.uri.pathSegments.last)}';
  final r = await Process.run('pdftoppm', [
    '-r',
    '300',
    '-png',
    '-f',
    '1',
    '-l',
    '3',
    f.path,
    prefix,
  ]);
  if (r.exitCode != 0) return (null, 'pdftoppm failed: ${r.stderr}');
  final pages =
      tmp
          .listSync()
          .whereType<File>()
          .where((p) => p.path.startsWith(prefix) && p.path.endsWith('.png'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final buf = StringBuffer();
  for (final p in pages) {
    buf.writeln(await _tesseract(p.path) ?? '');
  }
  return (buf.toString(), 'pdftoppm + tesseract (${pages.length} pages)');
}

const _noTesseract = 'needs tesseract (brew install tesseract)';

/// The largest PNG or JPEG embedded in an SVG as a base64 data URI (report
/// templates are often exported as an SVG wrapping one picture), written to
/// [tmp], or null when there is none. Vector-only SVGs are not rendered.
File? _svgPicture(File svg, Directory tmp) {
  final data = RegExp(r'data:image/(png|jpe?g);base64,([A-Za-z0-9+/=\s]+)')
      .allMatches(svg.readAsStringSync());
  RegExpMatch? best;
  for (final m in data) {
    if (best == null || m.group(2)!.length > best.group(2)!.length) best = m;
  }
  if (best == null) return null;
  final ext = best.group(1) == 'png' ? 'png' : 'jpg';
  return File('${tmp.path}/${_stem(svg.uri.pathSegments.last)}_svg.$ext')
    ..writeAsBytesSync(
      base64.decode(best.group(2)!.replaceAll(RegExp(r'\s'), '')),
    );
}

/// psm 4 on a 2x greyscale copy read 71/112 hand-checked rows on eight
/// sample reports against 48/112 for psm 6 on the original (psm 6 lost
/// whole tables with coloured or bordered rows). SWAIVA_REPORT_PSM overrides.
Future<String?> _tesseract(String path) async {
  if (!await _has('tesseract')) return null;
  final psm = Platform.environment['SWAIVA_REPORT_PSM'] ?? '4';
  var input = path;
  File? scaled;
  if (await _has('magick')) {
    scaled = File(
      '${Directory.systemTemp.path}/swaiva_ocr_'
      '${DateTime.now().microsecondsSinceEpoch}.png',
    );
    final m = await Process.run('magick', [
      path,
      '-background',
      'white',
      '-flatten',
      '-resize',
      '200%',
      '-colorspace',
      'Gray',
      '-normalize',
      scaled.path,
    ]);
    if (m.exitCode == 0) input = scaled.path;
  }
  try {
    final r = await Process.run('tesseract', [input, '-', '--psm', psm]);
    return r.exitCode == 0 ? r.stdout as String : null;
  } finally {
    if (scaled != null && scaled.existsSync()) scaled.deleteSync();
  }
}

Future<bool> _has(String tool) async =>
    (await Process.run('which', [tool])).exitCode == 0;
