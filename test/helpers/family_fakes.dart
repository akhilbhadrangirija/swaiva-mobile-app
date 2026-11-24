import 'dart:async';

import 'package:swaiva_app/features/family/data/family_backend.dart';
import 'package:swaiva_app/features/family/domain/family_alert.dart';

/// In-memory stand-in for Firestore + anonymous auth, shared by two "phones"
/// via [FakeFamilyCloud]. Mirrors what the security rules enforce.
class FakeFamilyCloud {
  final Map<String, ({String inviter, DateTime expiresAt})> invites = {};
  final Map<String, RemotePair> pairs = {};
  final Map<String, Map<String, Object?>> alerts = {};
  final Map<String, List<String>> devices = {};
  // ignore: close_sinks
  final _pairChanges = StreamController<String>.broadcast();
  DateTime now = DateTime(2026, 11, 24, 10);
  var _alertSeq = 0;

  void _changed(String pairId) => _pairChanges.add(pairId);

  /// Simulates the unpair Cloud Function.
  void clearAlertsOf(String pairId) =>
      alerts.removeWhere((_, a) => a['pairId'] == pairId);
}

class FakeFamilyBackend implements FamilyBackend {
  final FakeFamilyCloud cloud;
  final String? uid;
  FakeFamilyBackend(this.cloud, this.uid);

  final List<Map<String, Object?>> sent = [];

  String get _me => uid ?? (throw StateError('signed out'));

  @override
  Future<String?> ensureSignedIn() async => uid;

  @override
  Future<void> registerDeviceToken(String token) async {
    final list = cloud.devices.putIfAbsent(_me, () => [])..remove(token);
    list.add(token);
    if (list.length > 5) list.removeAt(0);
  }

  @override
  Future<void> createInvite(String hash, DateTime expiresAt) async {
    assert(expiresAt.difference(cloud.now) <= const Duration(minutes: 15));
    cloud.invites[hash] = (inviter: _me, expiresAt: expiresAt);
  }

  @override
  Future<void> cancelInvite(String hash) async => cloud.invites.remove(hash);

  @override
  Stream<RemotePair?> watchPair(String pairId) {
    StreamSubscription<String>? sub;
    // Closed by the listener's cancel.
    // ignore: close_sinks
    late final StreamController<RemotePair?> c;
    c = StreamController<RemotePair?>(
      onListen: () {
        c.add(cloud.pairs[pairId]);
        sub = cloud._pairChanges.stream
            .where((id) => id == pairId)
            .listen((_) => c.add(cloud.pairs[pairId]));
      },
      onCancel: () => sub?.cancel(),
    );
    return c.stream;
  }

  @override
  Future<RemotePair> join(String hash) async {
    final invite = cloud.invites[hash];
    if (invite == null) throw const InviteInvalid('used, cancelled or expired');
    if (!invite.expiresAt.isAfter(cloud.now)) {
      throw const InviteInvalid('expired');
    }
    if (invite.inviter == _me) throw const InviteInvalid('own code');
    final pair = RemotePair(id: hash, inviter: invite.inviter, joiner: _me);
    // One transaction: create the pair, delete the invite.
    cloud.pairs[hash] = pair;
    cloud.invites.remove(hash);
    cloud._changed(hash);
    return pair;
  }

  @override
  Future<void> deletePair(String pairId) async {
    final pair = cloud.pairs[pairId];
    if (pair == null) return;
    if (pair.inviter != _me && pair.joiner != _me) {
      throw StateError('permission-denied');
    }
    cloud.pairs.remove(pairId);
    cloud.clearAlertsOf(pairId);
    cloud._changed(pairId);
  }

  @override
  Future<int> sendAlert({
    required String pairId,
    required String to,
    required FamilyAlertContent content,
    required DateTime expireAt,
  }) async {
    final pair = cloud.pairs[pairId];
    if (pair == null || pair.peerOf(_me) != to) {
      throw StateError('permission-denied');
    }
    final doc = <String, Object?>{
      'from': _me,
      'to': to,
      'pairId': pairId,
      'reportLabel': content.reportLabel,
      'relativeDate': content.relativeDate,
      'items': content.items.map((i) => i.toMap()).toList(),
      'expireAt': expireAt,
    };
    cloud.alerts['a${cloud._alertSeq++}'] = doc;
    sent.add(doc);
    return doc.toString().length;
  }

  @override
  Future<List<RemoteAlert>> fetchAlerts() async => [
    for (final e in cloud.alerts.entries)
      if (e.value['to'] == _me)
        RemoteAlert(
          id: e.key,
          from: e.value['from']! as String,
          pairId: e.value['pairId']! as String,
          content: FamilyAlertContent(
            reportLabel: e.value['reportLabel']! as String,
            relativeDate: e.value['relativeDate']! as String,
            items: (e.value['items']! as List)
                .map(AlertItem.fromMap)
                .whereType<AlertItem>()
                .toList(),
          ),
        ),
  ];

  @override
  Future<void> deleteAlert(String id) async {
    if (cloud.alerts[id]?['to'] != _me) throw StateError('permission-denied');
    cloud.alerts.remove(id);
  }
}
