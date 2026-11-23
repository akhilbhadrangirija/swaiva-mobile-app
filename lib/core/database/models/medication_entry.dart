import 'dart:convert';

/// Medication record per PRD section 3.3
class MedicationEntry {
  final String id;
  final String docId;
  final String drugNameRaw;
  final String? genericName;
  final String? dosage;
  final String? frequency;
  final int? durationDays;
  final int prescribedAt;
  final int pageNum;
  final String bboxJson;
  final double confidence;
  final bool isUserVerified;

  MedicationEntry({
    required this.id,
    required this.docId,
    required this.drugNameRaw,
    this.genericName,
    this.dosage,
    this.frequency,
    this.durationDays,
    required this.prescribedAt,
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
      'drug_name_raw': drugNameRaw,
      'generic_name': genericName,
      'dosage': dosage,
      'frequency': frequency,
      'duration_days': durationDays,
      'prescribed_at': prescribedAt,
      'page_num': pageNum,
      'bbox_json': bboxJson,
      'confidence': confidence,
      'is_user_verified': isUserVerified ? 1 : 0,
    };
  }

  factory MedicationEntry.fromMap(Map<String, dynamic> map) {
    return MedicationEntry(
      id: map['id'] as String,
      docId: map['doc_id'] as String,
      drugNameRaw: map['drug_name_raw'] as String,
      genericName: map['generic_name'] as String?,
      dosage: map['dosage'] as String?,
      frequency: map['frequency'] as String?,
      durationDays: map['duration_days'] as int?,
      prescribedAt: map['prescribed_at'] as int,
      pageNum: map['page_num'] as int,
      bboxJson: map['bbox_json'] as String,
      confidence: (map['confidence'] as num).toDouble(),
      isUserVerified: (map['is_user_verified'] as int? ?? 0) == 1,
    );
  }
}
