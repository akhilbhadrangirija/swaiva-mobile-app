import 'package:flutter/foundation.dart';

import 'consent_record.dart';

/// Row of `send_log`: one per cloud call. By design there is no field for
/// the payload, question or answer text (privacy invariant 4).
@immutable
class SendLogEntry {
  final int id;
  final int profileId;
  final ConsentPurpose purpose;
  final String provider;
  final String model;
  final int factCount;
  final int charsSent;
  final int sentAt;

  const SendLogEntry({
    required this.id,
    required this.profileId,
    required this.purpose,
    required this.provider,
    required this.model,
    required this.factCount,
    required this.charsSent,
    required this.sentAt,
  });

  factory SendLogEntry.fromMap(Map<String, dynamic> map) => SendLogEntry(
    id: map['id'] as int,
    profileId: map['profile_id'] as int,
    purpose: ConsentPurpose.fromString(map['purpose'] as String),
    provider: map['provider'] as String,
    model: map['model'] as String,
    factCount: map['fact_count'] as int,
    charsSent: map['chars_sent'] as int,
    sentAt: map['sent_at'] as int,
  );
}
