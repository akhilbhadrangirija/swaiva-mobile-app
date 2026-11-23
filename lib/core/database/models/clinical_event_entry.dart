import 'dart:convert';

/// Clinical event type per PRD section 3.4
enum ClinicalEventType {
  finding('FINDING'),
  impression('IMPRESSION'),
  procedure('PROCEDURE'),
  followUp('FOLLOW_UP');

  final String value;
  const ClinicalEventType(this.value);

  static ClinicalEventType fromString(String val) {
    return ClinicalEventType.values.firstWhere(
      (e) => e.value == val,
      orElse: () => ClinicalEventType.finding,
    );
  }
}

/// Clinical event entity per PRD section 3.4
class ClinicalEventEntry {
  final String id;
  final String docId;
  final ClinicalEventType eventType;
  final String summaryText;
  final int eventDate;
  final int pageNum;
  final String bboxJson;
  final double confidence;

  ClinicalEventEntry({
    required this.id,
    required this.docId,
    required this.eventType,
    required this.summaryText,
    required this.eventDate,
    required this.pageNum,
    required this.bboxJson,
    required this.confidence,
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
      'event_type': eventType.value,
      'summary_text': summaryText,
      'event_date': eventDate,
      'page_num': pageNum,
      'bbox_json': bboxJson,
      'confidence': confidence,
    };
  }

  factory ClinicalEventEntry.fromMap(Map<String, dynamic> map) {
    return ClinicalEventEntry(
      id: map['id'] as String,
      docId: map['doc_id'] as String,
      eventType: ClinicalEventType.fromString(map['event_type'] as String),
      summaryText: map['summary_text'] as String,
      eventDate: map['event_date'] as int,
      pageNum: map['page_num'] as int,
      bboxJson: map['bbox_json'] as String,
      confidence: (map['confidence'] as num).toDouble(),
    );
  }
}
