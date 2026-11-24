import 'package:flutter/foundation.dart';

/// Purpose of a cloud call. One consent switch per purpose per profile.
enum ConsentPurpose {
  readReport('read_report'),
  explain('explain'),
  visitBrief('visit_brief'),

  /// Family alerts to the paired phone (pairing demo). Not a Gemini call.
  shareAlerts('share_alerts');

  /// The purposes that call Gemini (Privacy Center's cloud switches).
  static const List<ConsentPurpose> gemini = [readReport, explain, visitBrief];

  bool get isGemini => this != shareAlerts;

  final String value;
  const ConsentPurpose(this.value);

  static ConsentPurpose fromString(String v) =>
      ConsentPurpose.values.firstWhere((p) => p.value == v);
}

/// Row of `consents`. The table is append-only: every change is a new row,
/// and the latest row per (profile, purpose) is the current state.
@immutable
class ConsentRecord {
  final int id;
  final int profileId;
  final ConsentPurpose purpose;
  final bool granted;
  final String noticeVersion;
  final int changedAt;

  const ConsentRecord({
    required this.id,
    required this.profileId,
    required this.purpose,
    required this.granted,
    required this.noticeVersion,
    required this.changedAt,
  });

  factory ConsentRecord.fromMap(Map<String, dynamic> map) => ConsentRecord(
    id: map['id'] as int,
    profileId: map['profile_id'] as int,
    purpose: ConsentPurpose.fromString(map['purpose'] as String),
    granted: (map['granted'] as int) == 1,
    noticeVersion: map['notice_version'] as String,
    changedAt: map['changed_at'] as int,
  );
}
