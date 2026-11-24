import 'package:flutter/foundation.dart';

import '../domain/family_alert.dart';

/// The pair as Firebase holds it: two anonymous account ids, nothing else.
@immutable
class RemotePair {
  final String id;
  final String inviter;
  final String joiner;
  const RemotePair({
    required this.id,
    required this.inviter,
    required this.joiner,
  });

  String peerOf(String uid) => uid == inviter ? joiner : inviter;
}

/// An alert addressed to this phone.
@immutable
class RemoteAlert {
  final String id;
  final String from;
  final String pairId;
  final FamilyAlertContent content;
  const RemoteAlert({
    required this.id,
    required this.from,
    required this.pairId,
    required this.content,
  });
}

/// A used, cancelled, expired or own code.
class InviteInvalid implements Exception {
  final String reason;
  const InviteInvalid(this.reason);
  @override
  String toString() => 'InviteInvalid($reason)';
}

/// Everything the pairing demo needs from Firebase (anonymous sign-in,
/// Firestore, the push token). Firestore holds only hashed invite ids,
/// account ids and alerts without values or names. The real implementation
/// is `FirestoreFamilyBackend`; tests use a fake.
abstract class FamilyBackend {
  /// The anonymous account id, signing in on first use. Null if Firebase is
  /// unavailable.
  Future<String?> ensureSignedIn();

  /// Adds a push token to `devices/{uid}` (at most 5 kept).
  Future<void> registerDeviceToken(String token);

  /// `pair_invites/{hash}`: inviter, createdAt (server), expiresAt.
  Future<void> createInvite(String hash, DateTime expiresAt);

  /// Deletes the invite (Cancel).
  Future<void> cancelInvite(String hash);

  /// Emits the pair while it exists and null once it is gone (or before it
  /// is created, for the inviter waiting on a scan).
  Stream<RemotePair?> watchPair(String pairId);

  /// One transaction: read the invite, check it, create the pair, delete the
  /// invite. Throws [InviteInvalid] for a used, cancelled, expired or own
  /// code.
  Future<RemotePair> join(String hash);

  /// Unpair: deletes `pairs/{id}`.
  Future<void> deletePair(String pairId);

  /// Writes `alerts/{id}` and returns the number of characters sent.
  Future<int> sendAlert({
    required String pairId,
    required String to,
    required FamilyAlertContent content,
    required DateTime expireAt,
  });

  /// Alerts addressed to this account.
  Future<List<RemoteAlert>> fetchAlerts();

  Future<void> deleteAlert(String id);
}
