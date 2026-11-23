/// User decision for Privacy Firewall disclosure
enum UserDecision {
  approvedOnce('APPROVED_ONCE'),
  cancelled('CANCELLED');

  final String value;
  const UserDecision(this.value);

  static UserDecision fromString(String val) {
    return UserDecision.values.firstWhere(
      (e) => e.value == val,
      orElse: () => UserDecision.cancelled,
    );
  }
}

/// Immutable local audit record of Privacy Firewall decisions per PRD section 3.5
class CloudConsentEntry {
  final String id;
  final int timestamp;
  final String destinationProvider;
  final String queryIntent;
  final String disclosedFieldsJson;
  final String payloadSha256;
  final UserDecision userDecision;

  CloudConsentEntry({
    required this.id,
    required this.timestamp,
    required this.destinationProvider,
    required this.queryIntent,
    required this.disclosedFieldsJson,
    required this.payloadSha256,
    required this.userDecision,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'timestamp': timestamp,
      'destination_provider': destinationProvider,
      'query_intent': queryIntent,
      'disclosed_fields_json': disclosedFieldsJson,
      'payload_sha256': payloadSha256,
      'user_decision': userDecision.value,
    };
  }

  factory CloudConsentEntry.fromMap(Map<String, dynamic> map) {
    return CloudConsentEntry(
      id: map['id'] as String,
      timestamp: map['timestamp'] as int,
      destinationProvider: map['destination_provider'] as String,
      queryIntent: map['query_intent'] as String,
      disclosedFieldsJson: map['disclosed_fields_json'] as String,
      payloadSha256: map['payload_sha256'] as String,
      userDecision: UserDecision.fromString(map['user_decision'] as String),
    );
  }
}
