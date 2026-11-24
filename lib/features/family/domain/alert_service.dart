import 'package:flutter/foundation.dart';

import '../../../core/cloud/cloud_config.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/profile_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../consent/data/consent_repository.dart';
import '../data/family_backend.dart';
import '../data/family_local_store.dart';
import 'alert_builder.dart';
import 'family_alert.dart';

/// Why no alert was written for a saved report.
enum AlertSkip {
  featureOff,
  sharingOff,
  notPaired,
  noAccount,
  nothingOutOfRange,
}

@immutable
class AlertOutcome {
  final bool sent;
  final AlertSkip? skipped;
  final int itemCount;
  const AlertOutcome.sent(this.itemCount) : sent = true, skipped = null;
  const AlertOutcome.skipped(AlertSkip this.skipped)
    : sent = false,
      itemCount = 0;
}

/// Family alerts (pairing demo plan, phase 4). Owner side: after a reviewed
/// report is saved, write one alert if "Share alerts" is on. Recipient side:
/// fetch alerts, keep them in the local inbox, delete them from Firebase.
class AlertService {
  static const String provider = 'firebase';
  static const String model = 'firestore';
  static const Duration alertLifetime = Duration(days: 7);

  final AppDatabase db;
  final FamilyBackend backend;
  final FamilyLocalStore store;
  final ConsentRepository consents;
  final CloudConfigSource config;
  final BiomarkerDictionary dictionary;
  final DateTime Function() _now;

  AlertService({
    required this.db,
    required this.backend,
    required this.store,
    required this.consents,
    required this.config,
    required this.dictionary,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const int _owner = ProfileIds.self;

  bool get _sharing => consents.isGranted(_owner, ConsentPurpose.shareAlerts);

  /// Call after a reviewed report is saved.
  Future<AlertOutcome> onReportSaved(String docId) async {
    if (!config.current.alertsEnabled) {
      return const AlertOutcome.skipped(AlertSkip.featureOff);
    }
    if (!_sharing) return const AlertOutcome.skipped(AlertSkip.sharingOff);
    final pair = store.pair();
    if (pair == null) return const AlertOutcome.skipped(AlertSkip.notPaired);
    final doc = db.getDocumentById(docId, profileId: _owner);
    if (doc == null) {
      return const AlertOutcome.skipped(AlertSkip.nothingOutOfRange);
    }
    final content = AlertBuilder.build(
      doc: doc,
      rows: db.getObservationsForDocument(docId, profileId: _owner),
      dictionary: dictionary,
      knownNames: [
        ...db.getProfiles().map((p) => p.displayName),
        pair.peerName,
      ].where((n) => n.trim().isNotEmpty),
      now: _now(),
    );
    if (content == null) {
      return const AlertOutcome.skipped(AlertSkip.nothingOutOfRange);
    }
    final uid = await backend.ensureSignedIn();
    if (uid == null) return const AlertOutcome.skipped(AlertSkip.noAccount);

    // Re-check right before sending: switching off or unpairing stops new
    // alerts at once.
    if (!_sharing) return const AlertOutcome.skipped(AlertSkip.sharingOff);
    final still = store.pair();
    if (still == null || still.pairId != pair.pairId) {
      return const AlertOutcome.skipped(AlertSkip.notPaired);
    }

    final chars = await backend.sendAlert(
      pairId: pair.pairId,
      to: pair.peerUid,
      content: content,
      expireAt: _now().add(alertLifetime),
    );
    db.insertSendLog(
      profileId: _owner,
      purpose: ConsentPurpose.shareAlerts,
      provider: provider,
      model: model,
      factCount: content.items.length,
      charsSent: chars,
    );
    return AlertOutcome.sent(content.items.length);
  }

  /// Recipient: move alerts from Firebase into the local inbox. Returns the
  /// number of new inbox entries.
  Future<int> syncInbox() async {
    if (!config.current.alertsEnabled) return 0;
    if (await backend.ensureSignedIn() == null) return 0;
    final pair = store.pair();
    var added = 0;
    for (final a in await backend.fetchAlerts()) {
      if (pair != null && a.pairId == pair.pairId && store.saveToInbox(a)) {
        added++;
      }
      // Saved here (or from a pair this phone no longer has): delete it.
      await backend.deleteAlert(a.id);
    }
    return added;
  }

  /// The inbox sentence, e.g. "Amma's new report: fasting glucose above
  /// the lab's printed range."
  static String headline(String peer, AlertItem item) =>
      "$peer's new report: ${testPhrase(item.test)} "
      "${item.direction.name} the lab's printed range.";

  /// "Fasting Glucose" → "fasting glucose"; "HbA1c", "TSH" stay as printed.
  static String testPhrase(String test) {
    final words = test.split(' ');
    final plain = words.every(
      (w) => w.isEmpty || RegExp(r'^[A-Z]?[a-z()\-/,.]*$').hasMatch(w),
    );
    return plain ? test.toLowerCase() : test;
  }
}
