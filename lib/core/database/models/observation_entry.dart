import 'dart:convert';

/// Abnormal flag status per PRD section 3.2
enum AbnormalFlag {
  normal('NORMAL'),
  high('HIGH'),
  low('LOW'),
  abnormal('ABNORMAL'),
  unknown('UNKNOWN');

  final String value;
  const AbnormalFlag(this.value);

  static AbnormalFlag fromString(String val) {
    return AbnormalFlag.values.firstWhere(
      (e) => e.value == val,
      orElse: () => AbnormalFlag.unknown,
    );
  }
}

/// Normalized observation biomarker entity
class ObservationEntry {
  final String id;
  final String docId;
  final String canonicalCode;
  final String rawTestName;
  final double? valueNumeric;
  final String valueText;
  final String? unit;
  final double? refRangeLow;
  final double? refRangeHigh;
  final String? refRangeRaw;
  final AbnormalFlag abnormalFlag;
  final int observedAt;
  final int pageNum;
  final String bboxJson;
  final double confidence;
  final bool isUserVerified;

  ObservationEntry({
    required this.id,
    required this.docId,
    required this.canonicalCode,
    required this.rawTestName,
    this.valueNumeric,
    required this.valueText,
    this.unit,
    this.refRangeLow,
    this.refRangeHigh,
    this.refRangeRaw,
    required this.abnormalFlag,
    required this.observedAt,
    required this.pageNum,
    required this.bboxJson,
    required this.confidence,
    this.isUserVerified = false,
  });

  List<double> get boundingBox {
    try {
      final decoded = jsonDecode(bboxJson) as List;
      return decoded.map((e) => (e as num).toDouble()).toList();
    } catch (_) {
      return [0.0, 0.0, 0.0, 0.0];
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'doc_id': docId,
      'canonical_code': canonicalCode,
      'raw_test_name': rawTestName,
      'value_numeric': valueNumeric,
      'value_text': valueText,
      'unit': unit,
      'ref_range_low': refRangeLow,
      'ref_range_high': refRangeHigh,
      'ref_range_raw': refRangeRaw,
      'abnormal_flag': abnormalFlag.value,
      'observed_at': observedAt,
      'page_num': pageNum,
      'bbox_json': bboxJson,
      'confidence': confidence,
      'is_user_verified': isUserVerified ? 1 : 0,
    };
  }

  factory ObservationEntry.fromMap(Map<String, dynamic> map) {
    return ObservationEntry(
      id: map['id'] as String,
      docId: map['doc_id'] as String,
      canonicalCode: map['canonical_code'] as String,
      rawTestName: map['raw_test_name'] as String,
      valueNumeric: (map['value_numeric'] as num?)?.toDouble(),
      valueText: map['value_text'] as String,
      unit: map['unit'] as String?,
      refRangeLow: (map['ref_range_low'] as num?)?.toDouble(),
      refRangeHigh: (map['ref_range_high'] as num?)?.toDouble(),
      refRangeRaw: map['ref_range_raw'] as String?,
      abnormalFlag: AbnormalFlag.fromString(map['abnormal_flag'] as String),
      observedAt: map['observed_at'] as int,
      pageNum: map['page_num'] as int,
      bboxJson: map['bbox_json'] as String,
      confidence: (map['confidence'] as num).toDouble(),
      isUserVerified: (map['is_user_verified'] as int? ?? 0) == 1,
    );
  }

  ObservationEntry copyWith({
    String? rawTestName,
    double? valueNumeric,
    String? valueText,
    String? unit,
    double? refRangeLow,
    double? refRangeHigh,
    String? refRangeRaw,
    AbnormalFlag? abnormalFlag,
    double? confidence,
    bool? isUserVerified,
  }) {
    return ObservationEntry(
      id: id,
      docId: docId,
      canonicalCode: canonicalCode,
      rawTestName: rawTestName ?? this.rawTestName,
      valueNumeric: valueNumeric ?? this.valueNumeric,
      valueText: valueText ?? this.valueText,
      unit: unit ?? this.unit,
      refRangeLow: refRangeLow ?? this.refRangeLow,
      refRangeHigh: refRangeHigh ?? this.refRangeHigh,
      refRangeRaw: refRangeRaw ?? this.refRangeRaw,
      abnormalFlag: abnormalFlag ?? this.abnormalFlag,
      observedAt: observedAt,
      pageNum: pageNum,
      bboxJson: bboxJson,
      confidence: confidence ?? this.confidence,
      isUserVerified: isUserVerified ?? this.isUserVerified,
    );
  }
}
