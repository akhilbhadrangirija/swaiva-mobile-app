import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/database/app_database.dart';
import '../domain/family_alert.dart';
import 'family_backend.dart';

enum PairRole { inviter, joiner }

/// This phone's pair. The other person's name is only stored here.
@immutable
class LocalPair {
  final String pairId;
  final String peerUid;
  final PairRole role;
  final String peerName;
  final int pairedAt;
  const LocalPair({
    required this.pairId,
    required this.peerUid,
    required this.role,
    required this.peerName,
    required this.pairedAt,
  });

  /// What to call the other person on this phone.
  String get displayName =>
      peerName.trim().isEmpty ? 'Your family member' : peerName.trim();
}

/// An alert saved to the local Family inbox.
@immutable
class InboxEntry {
  final String id;
  final String reportLabel;
  final String relativeDate;
  final List<AlertItem> items;
  final int receivedAt;
  final bool isRead;
  const InboxEntry({
    required this.id,
    required this.reportLabel,
    required this.relativeDate,
    required this.items,
    required this.receivedAt,
    required this.isRead,
  });
}

/// Local tables `family_pair` (at most one row) and `family_inbox`.
class FamilyLocalStore {
  final AppDatabase db;
  FamilyLocalStore(this.db);

  LocalPair? pair() {
    final r = db.getFamilyPair();
    if (r == null) return null;
    return LocalPair(
      pairId: r['pair_id'] as String,
      peerUid: r['peer_uid'] as String,
      role: PairRole.values.byName(r['role'] as String),
      peerName: r['peer_name'] as String,
      pairedAt: r['paired_at'] as int,
    );
  }

  void savePair({
    required String pairId,
    required String peerUid,
    required PairRole role,
    DateTime? now,
  }) => db.saveFamilyPair(
    pairId: pairId,
    peerUid: peerUid,
    role: role.name,
    pairedAt: (now ?? DateTime.now()).millisecondsSinceEpoch,
  );

  void setPeerName(String name) => db.setFamilyPeerName(name.trim());

  /// Forget the pair. The inbox is kept: it is this phone's copy.
  void clearPair() => db.clearFamilyPair();

  /// Saves an alert; returns false if it was already there.
  bool saveToInbox(RemoteAlert a, {DateTime? now}) => db.insertInboxEntry(
    id: a.id,
    pairId: a.pairId,
    reportLabel: a.content.reportLabel,
    relativeDate: a.content.relativeDate,
    itemsJson: jsonEncode(a.content.items.map((i) => i.toMap()).toList()),
    receivedAt: (now ?? DateTime.now()).millisecondsSinceEpoch,
  );

  List<InboxEntry> inbox() => db
      .getInboxEntries()
      .map(
        (r) => InboxEntry(
          id: r['id'] as String,
          reportLabel: r['report_label'] as String,
          relativeDate: r['relative_date'] as String,
          items: (jsonDecode(r['items_json'] as String) as List)
              .map(AlertItem.fromMap)
              .whereType<AlertItem>()
              .toList(),
          receivedAt: r['received_at'] as int,
          isRead: (r['is_read'] as int) == 1,
        ),
      )
      .toList();

  int unreadCount() => db.unreadInboxCount();

  void markAllRead() => db.markInboxRead();
}
