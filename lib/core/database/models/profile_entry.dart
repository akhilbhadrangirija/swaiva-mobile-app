import 'package:flutter/foundation.dart';

/// One owner per phone (pairing demo plan): the profile id is always 1.
class ProfileIds {
  ProfileIds._();
  static const int self = 1;
}

enum ProfileRelation {
  self('self'),
  parent('parent');

  final String value;
  const ProfileRelation(this.value);

  static ProfileRelation fromString(String v) =>
      ProfileRelation.values.firstWhere((r) => r.value == v);
}

/// Row of `profiles`. Two rows at most in this build.
@immutable
class ProfileEntry {
  final int id;
  final String displayName;
  final ProfileRelation relation;
  final int createdAt;

  const ProfileEntry({
    required this.id,
    required this.displayName,
    required this.relation,
    required this.createdAt,
  });


  factory ProfileEntry.fromMap(Map<String, dynamic> map) => ProfileEntry(
    id: map['id'] as int,
    displayName: map['display_name'] as String,
    relation: ProfileRelation.fromString(map['relation'] as String),
    createdAt: map['created_at'] as int,
  );
}
