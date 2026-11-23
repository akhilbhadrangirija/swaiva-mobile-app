import '../../../core/cloud/cloud_gateway.dart';
import 'draft_result.dart';

/// JSON schema Gemini must follow (Firebase AI Logic `responseJsonSchema`).
const Map<String, Object?> kExtractionSchema = {
  'type': 'object',
  'properties': {
    'results': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'test_name': {'type': 'string'},
          'value': {'type': 'string'},
          'unit': {'type': 'string'},
          'reference_range': {'type': 'string'},
        },
        'required': ['test_name', 'value'],
      },
    },
  },
  'required': ['results'],
};

/// Structures scrubbed OCR text into draft rows via [CloudGateway]
/// (purpose `read_report`). Rows are only suggestions: the user reviews
/// every row before anything is saved.
class CloudExtractor {
  final CloudGateway gateway;
  CloudExtractor(this.gateway);

  Future<List<DraftResult>> extract({
    required int profileId,
    required String scrubbedText,
  }) async {
    final json = await gateway.extractReport(
      profileId: profileId,
      scrubbedText: scrubbedText,
      jsonSchema: kExtractionSchema,
    );
    return parse(json, sourceText: scrubbedText);
  }

  /// Keeps only rows whose value is actually printed in [sourceText], so a
  /// value the model invented can never reach the review screen.
  static List<DraftResult> parse(
    Map<String, dynamic> json, {
    required String sourceText,
  }) {
    final rows = json['results'];
    if (rows is! List) return const [];
    final out = <DraftResult>[];
    for (final r in rows) {
      if (r is! Map) continue;
      final name = (r['test_name'] ?? '').toString().trim();
      final value = (r['value'] ?? '').toString().trim();
      if (name.isEmpty || value.isEmpty) continue;
      if (!_printedIn(value, sourceText)) continue;
      out.add(DraftResult(
        testName: name,
        valueText: value,
        unit: (r['unit'] ?? '').toString().trim(),
        refText: (r['reference_range'] ?? '').toString().trim(),
        source: DraftSource.cloud,
      ));
    }
    return out;
  }

  static bool _printedIn(String value, String source) {
    final v = RegExp.escape(value);
    return RegExp('(?<![\\d.])$v(?![\\d])', caseSensitive: false)
        .hasMatch(source);
  }
}
