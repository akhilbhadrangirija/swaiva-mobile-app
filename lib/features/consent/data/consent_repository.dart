import 'dart:async';

import '../../../core/database/app_database.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/profile_entry.dart';

/// Thrown when the parent's consent is recorded without the parent's own
/// "I agree" (privacy invariant 3).
class ParentAgreementRequired implements Exception {
  @override
  String toString() =>
      'ParentAgreementRequired: the parent must tap "I agree" themselves';
}

/// A consent change, broadcast so screens and queued calls react at once.
class ConsentChange {
  final int profileId;
  final ConsentPurpose purpose;
  final bool granted;
  const ConsentChange(this.profileId, this.purpose, this.granted);
}

/// Consent per profile and purpose over the append-only `consents` table.
class ConsentRepository {
  /// Bump when the notice text changes; consents given to an older notice
  /// version are treated as not given.
  static const String noticeVersion = 'v1';

  final AppDatabase db;
  final _changes = StreamController<ConsentChange>.broadcast();

  ConsentRepository(this.db);

  Stream<ConsentChange> get changes => _changes.stream;

  /// True only if the latest row is a grant for the current notice version.
  bool isGranted(int profileId, ConsentPurpose purpose) {
    final latest = db.getLatestConsent(profileId: profileId, purpose: purpose);
    return latest != null &&
        latest.granted &&
        latest.noticeVersion == noticeVersion;
  }

  /// Whether the notice was ever answered for this purpose (decides if the
  /// one-screen notice must be shown before the first cloud call).
  bool hasDecided(int profileId, ConsentPurpose purpose) {
    final latest = db.getLatestConsent(profileId: profileId, purpose: purpose);
    return latest != null && latest.noticeVersion == noticeVersion;
  }

  /// Records "I agree". For the parent's profile, [agreedBySubject] must be
  /// true: the parent tapped "I agree" on the notice themselves.
  ConsentRecord grant(
    int profileId,
    ConsentPurpose purpose, {
    required bool agreedBySubject,
    DateTime? now,
  }) {
    final profile = db.getProfile(profileId);
    if (profile == null) throw ArgumentError('Unknown profile $profileId');
    if (profile.relation == ProfileRelation.parent && !agreedBySubject) {
      throw ParentAgreementRequired();
    }
    final rec = db.insertConsent(
      profileId: profileId,
      purpose: purpose,
      granted: true,
      noticeVersion: noticeVersion,
      now: now,
    );
    _changes.add(ConsentChange(profileId, purpose, true));
    return rec;
  }

  /// Turns the switch off. Takes effect immediately: the gateway re-checks
  /// consent right before every network call, including queued ones.
  ConsentRecord revoke(int profileId, ConsentPurpose purpose, {DateTime? now}) {
    final rec = db.insertConsent(
      profileId: profileId,
      purpose: purpose,
      granted: false,
      noticeVersion: noticeVersion,
      now: now,
    );
    _changes.add(ConsentChange(profileId, purpose, false));
    return rec;
  }

  List<ConsentRecord> history(int profileId) =>
      db.getConsentHistory(profileId: profileId);

  void dispose() => _changes.close();
}
