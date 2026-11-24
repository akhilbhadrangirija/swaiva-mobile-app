import 'package:flutter/foundation.dart';

import '../data/family_backend.dart';
import '../data/family_local_store.dart';
import 'pair_code.dart';

/// A live invite on phone A. [code] is only ever shown in the QR.
@immutable
class PendingInvite {
  final String code;
  final String hash;
  final DateTime expiresAt;
  const PendingInvite(this.code, this.hash, this.expiresAt);

  String get qrData => PairCode.toUri(code);
}

/// Thrown when this phone already has a pair (one pair per phone).
class AlreadyPaired implements Exception {
  const AlreadyPaired();
}

/// Thrown when there is no account (Firebase not configured or offline).
class FamilyUnavailable implements Exception {
  const FamilyUnavailable();
}

/// QR pairing (pairing demo plan, phase 3): invite, join, unpair.
class PairingService {
  final FamilyBackend backend;
  final FamilyLocalStore store;
  final DateTime Function() _now;

  PairingService(this.backend, this.store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  Future<String> _uid() async {
    final uid = await backend.ensureSignedIn();
    if (uid == null) throw const FamilyUnavailable();
    return uid;
  }

  /// Phone A: a fresh one-time code; Firebase gets only its hash.
  Future<PendingInvite> createInvite() async {
    if (store.pair() != null) throw const AlreadyPaired();
    await _uid();
    final code = PairCode.generate();
    final hash = PairCode.hash(code);
    final expiresAt = _now().add(PairCode.lifetime);
    await backend.createInvite(hash, expiresAt);
    return PendingInvite(code, hash, expiresAt);
  }

  Future<void> cancelInvite(PendingInvite invite) =>
      backend.cancelInvite(invite.hash);

  /// Phone A: the pair for [invite] appeared; remember it locally.
  Future<LocalPair> completeAsInviter(RemotePair pair) async {
    final me = await _uid();
    if (pair.inviter != me) throw const InviteInvalid('not my invite');
    store.savePair(
      pairId: pair.id,
      peerUid: pair.joiner,
      role: PairRole.inviter,
      now: _now(),
    );
    return store.pair()!;
  }

  /// Phone B: scanned text → pair. Throws [InviteInvalid] for anything that
  /// is not a live invite from another account.
  Future<LocalPair> join(String scanned) async {
    if (store.pair() != null) throw const AlreadyPaired();
    final code = PairCode.parse(scanned);
    if (code == null) throw const InviteInvalid('not a Swaiva code');
    await _uid();
    final pair = await backend.join(PairCode.hash(code));
    store.savePair(
      pairId: pair.id,
      peerUid: pair.inviter,
      role: PairRole.joiner,
      now: _now(),
    );
    return store.pair()!;
  }

  /// Either phone: delete the pair in Firebase, then forget it here. The
  /// other phone forgets it when it sees the pair is gone.
  Future<void> unpair() async {
    final pair = store.pair();
    if (pair == null) return;
    await backend.deletePair(pair.pairId);
    store.clearPair();
  }

  /// Called when the pair document is seen to be gone (the other person
  /// unpaired). Returns true if this phone forgot a pair.
  bool forgetIfGone(String pairId) {
    final pair = store.pair();
    if (pair == null || pair.pairId != pairId) return false;
    store.clearPair();
    return true;
  }
}
