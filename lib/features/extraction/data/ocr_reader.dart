import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';

import '../../../core/ai/local_document_extractor.dart';
import '../../../core/database/models/observation_entry.dart';
import '../domain/draft_result.dart';
import '../domain/on_device_drafts.dart';

/// OCR text of a report plus what was detected on the phone.
class OcrText {
  final String text;
  final int? detectedReportDate;

  /// Result rows read on the phone from the page layout (empty when none
  /// were found or no layout was available). Shown only as suggestions.
  final List<DraftResult> localRows;

  const OcrText(
    this.text, {
    this.detectedReportDate,
    this.localRows = const [],
  });
}

/// Reads text without saving anything (used by the cloud and manual paths;
/// the on-device path keeps the prototype's extract-and-save flow).
abstract class OcrReader {
  Future<OcrText> read({required List<int> bytes, required String mimeType});
}

/// ML Kit OCR on the phone, reusing the prototype extractor's report-date
/// detection.
class MlKitOcrReader implements OcrReader {
  final LocalDocumentExtractor extractor;
  MlKitOcrReader(this.extractor);

  @override
  Future<OcrText> read({
    required List<int> bytes,
    required String mimeType,
  }) async {
    final tmp = await getTemporaryDirectory();
    final pages = <File>[];
    try {
      if (mimeType == 'application/pdf') {
        try {
          var i = 0;
          await for (final page in Printing.raster(
            Uint8List.fromList(bytes),
            pages: [0, 1, 2],
            dpi: 150,
          )) {
            final f = File('${tmp.path}/ocr_${DateTime.now().microsecondsSinceEpoch}_$i.png');
            await f.writeAsBytes(await page.toPng());
            pages.add(f);
            i++;
          }
        } catch (_) {
          // Text PDF without raster support: use embedded text.
          return OcrText(utf8.decode(bytes, allowMalformed: true));
        }
      } else {
        final f = File('${tmp.path}/ocr_${DateTime.now().microsecondsSinceEpoch}.jpg');
        await f.writeAsBytes(bytes);
        pages.add(f);
      }

      final buffer = StringBuffer();
      final observations = <ObservationEntry>[];
      int? date;
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        for (final f in pages) {
          final rec = await recognizer.processImage(InputImage.fromFilePath(f.path));
          final img = await _size(f);
          final s = extractor.extractFromRecognizedText(
            docId: 'ocr-only',
            recognizedText: rec,
            imageWidth: img.$1,
            imageHeight: img.$2,
            // Drafts show only what is printed on each row (D-042).
            printedOnly: true,
          );
          date ??= s.detectedReportDate;
          observations.addAll(s.observations);
          buffer.writeln(rec.text);
        }
      } finally {
        await recognizer.close();
      }
      final text = buffer.toString();
      return OcrText(
        text,
        detectedReportDate: date,
        localRows: OnDeviceDrafts.fromObservations(
          observations,
          ocrText: text,
          dictionary: extractor.dictionary,
        ),
      );
    } finally {
      for (final f in pages) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }

  static Future<(double, double)> _size(File f) async {
    try {
      final codec = await ui.instantiateImageCodec(await f.readAsBytes());
      final frame = await codec.getNextFrame();
      return (frame.image.width.toDouble(), frame.image.height.toDouble());
    } catch (_) {
      return (1000.0, 1400.0);
    }
  }
}
