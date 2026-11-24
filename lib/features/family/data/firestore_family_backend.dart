import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../domain/family_alert.dart';
import 'family_backend.dart';

/// Firebase side of the pairing demo. With `family_push.dart`, the only
/// files allowed to import firebase_auth, cloud_firestore or
/// firebase_messaging (architecture test).
///
/// Collections (none hold health records or names):
/// - `devices/{uid}`: tokens (max 5), updatedAt
/// - `pair_invites/{sha256(code)}`: inviter, createdAt, expiresAt
/// - `pairs/{inviteId}`: inviter, joiner, members, createdAt
/// - `alerts/{id}`: from, to, pairId, reportLabel, relativeDate,
///   items [{test, direction}], createdAt, expireAt
class FirestoreFamilyBackend implements FamilyBackend {
  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _dbOverride;

  /// Instances are looked up on first use, so building the backend never
  /// touches Firebase.
  FirestoreFamilyBackend({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _authOverride = auth,
      _dbOverride = firestore;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  static const int maxTokens = 5;

  CollectionReference<Map<String, dynamic>> get _invites =>
      _db.collection('pair_invites');
  CollectionReference<Map<String, dynamic>> get _pairs =>
      _db.collection('pairs');
  CollectionReference<Map<String, dynamic>> get _alerts =>
      _db.collection('alerts');

  @override
  Future<String?> ensureSignedIn() async {
    try {
      final current = _auth.currentUser;
      if (current != null) return current.uid;
      final cred = await _auth.signInAnonymously();
      return cred.user?.uid;
    } catch (e) {
      if (kDebugMode) {
        final code = e is FirebaseAuthException ? ' ${e.code} ${e.message}' : '';
        debugPrint('[Family] sign-in failed: ${e.runtimeType}$code');
      }
      return null;
    }
  }

  String get _me {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  @override
  Future<void> registerDeviceToken(String token) async {
    final ref = _db.collection('devices').doc(_me);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final tokens = [
        ...((snap.data()?['tokens'] as List?) ?? const []).whereType<String>(),
      ]..remove(token);
      tokens.add(token);
      final kept = tokens.length > maxTokens
          ? tokens.sublist(tokens.length - maxTokens)
          : tokens;
      tx.set(ref, {'tokens': kept, 'updatedAt': FieldValue.serverTimestamp()});
    });
  }

  @override
  Future<void> createInvite(String hash, DateTime expiresAt) =>
      _invites.doc(hash).set({
        'inviter': _me,
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(expiresAt),
      });

  @override
  Future<void> cancelInvite(String hash) => _invites.doc(hash).delete();

  @override
  Stream<RemotePair?> watchPair(String pairId) =>
      _pairs.doc(pairId).snapshots().map((s) {
        final d = s.data();
        if (!s.exists || d == null) return null;
        return RemotePair(
          id: s.id,
          inviter: d['inviter'] as String,
          joiner: d['joiner'] as String,
        );
      });

  @override
  Future<RemotePair> join(String hash) async {
    final me = _me;
    try {
      return await _db.runTransaction((tx) async {
        final inviteRef = _invites.doc(hash);
        final invite = await tx.get(inviteRef);
        final data = invite.data();
        if (!invite.exists || data == null) {
          throw const InviteInvalid('used, cancelled or expired');
        }
        final inviter = data['inviter'] as String?;
        final expiresAt = (data['expiresAt'] as Timestamp?)?.toDate();
        if (inviter == null ||
            expiresAt == null ||
            !expiresAt.isAfter(DateTime.now())) {
          throw const InviteInvalid('expired');
        }
        if (inviter == me) throw const InviteInvalid('own code');
        tx.set(_pairs.doc(hash), {
          'inviter': inviter,
          'joiner': me,
          'members': [inviter, me],
          'createdAt': FieldValue.serverTimestamp(),
        });
        tx.delete(inviteRef);
        return RemotePair(id: hash, inviter: inviter, joiner: me);
      });
    } on FirebaseException catch (e) {
      // The rules refuse expired or already-used invites.
      if (e.code == 'permission-denied' || e.code == 'not-found') {
        throw InviteInvalid(e.code);
      }
      rethrow;
    }
  }

  @override
  Future<void> deletePair(String pairId) => _pairs.doc(pairId).delete();

  @override
  Future<int> sendAlert({
    required String pairId,
    required String to,
    required FamilyAlertContent content,
    required DateTime expireAt,
  }) async {
    final fields = {
      'from': _me,
      'to': to,
      'pairId': pairId,
      'reportLabel': content.reportLabel,
      'relativeDate': content.relativeDate,
      'items': content.items.map((i) => i.toMap()).toList(),
    };
    await _alerts.add({
      ...fields,
      'createdAt': FieldValue.serverTimestamp(),
      'expireAt': Timestamp.fromDate(expireAt),
    });
    // Counted for the send log (no content is stored there).
    return jsonEncode(fields).length;
  }

  @override
  Future<List<RemoteAlert>> fetchAlerts() async {
    final snap = await _alerts
        .where('to', isEqualTo: _me)
        .orderBy('createdAt')
        .get();
    return [
      for (final d in snap.docs)
        if (_parse(d.id, d.data()) case final RemoteAlert a) a,
    ];
  }

  static RemoteAlert? _parse(String id, Map<String, dynamic> d) {
    final items = ((d['items'] as List?) ?? const [])
        .map(AlertItem.fromMap)
        .whereType<AlertItem>()
        .take(FamilyAlertContent.maxItems)
        .toList();
    final from = d['from'], pairId = d['pairId'];
    if (from is! String || pairId is! String || items.isEmpty) return null;
    return RemoteAlert(
      id: id,
      from: from,
      pairId: pairId,
      content: FamilyAlertContent(
        reportLabel: (d['reportLabel'] as String?) ?? 'report',
        relativeDate: (d['relativeDate'] as String?) ?? '',
        items: items,
      ),
    );
  }

  @override
  Future<void> deleteAlert(String id) => _alerts.doc(id).delete();
}
