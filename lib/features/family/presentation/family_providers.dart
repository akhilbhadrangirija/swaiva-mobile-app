import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../consent/presentation/consent_providers.dart';
import '../../vault/presentation/vault_providers.dart';
import '../data/family_backend.dart';
import '../data/family_local_store.dart';
import '../data/family_push.dart';
import '../data/firestore_family_backend.dart';
import '../domain/alert_service.dart';
import '../domain/pairing_service.dart';

/// Null when Firebase is not configured: pairing and alerts are then off.
final familyBackendProvider = Provider<FamilyBackend?>((ref) {
  if (!ref.watch(cloudAvailabilityProvider).isReady) return null;
  return FirestoreFamilyBackend();
});

final familyPushProvider = Provider<FamilyPush?>((ref) {
  if (!ref.watch(cloudAvailabilityProvider).isReady) return null;
  return FamilyPush();
});

final familyLocalStoreProvider = Provider<FamilyLocalStore>(
  (ref) => FamilyLocalStore(ref.watch(databaseProvider)),
);

final pairingServiceProvider = Provider<PairingService?>((ref) {
  final backend = ref.watch(familyBackendProvider);
  if (backend == null) return null;
  return PairingService(backend, ref.watch(familyLocalStoreProvider));
});

final alertServiceProvider = Provider<AlertService?>((ref) {
  final backend = ref.watch(familyBackendProvider);
  if (backend == null) return null;
  return AlertService(
    db: ref.watch(databaseProvider),
    backend: backend,
    store: ref.watch(familyLocalStoreProvider),
    consents: ref.watch(consentRepositoryProvider),
    config: ref.watch(cloudConfigSourceProvider),
    dictionary:
        ref.watch(biomarkerDictionaryProvider).value ??
        BiomarkerDictionary(const []),
  );
});

/// This phone's pair, kept in step with Firebase: when the other person
/// unpairs, the pair document disappears and this phone forgets it.
final familyPairProvider =
    StateNotifierProvider<FamilyPairNotifier, LocalPair?>((ref) {
      return FamilyPairNotifier(
        ref.watch(familyLocalStoreProvider),
        ref.watch(familyBackendProvider),
        ref.watch(pairingServiceProvider),
      );
    });

class FamilyPairNotifier extends StateNotifier<LocalPair?> {
  final FamilyLocalStore _store;
  final FamilyBackend? _backend;
  final PairingService? _pairing;
  StreamSubscription<RemotePair?>? _sub;

  FamilyPairNotifier(this._store, this._backend, this._pairing)
    : super(_store.pair()) {
    _watch();
  }

  void refresh() {
    if (!mounted) return;
    state = _store.pair();
    _watch();
  }

  void _watch() {
    _sub?.cancel();
    _sub = null;
    final pair = state;
    final backend = _backend;
    if (pair == null || backend == null) return;
    _sub = backend
        .watchPair(pair.pairId)
        .listen(
          (remote) {
            if (remote == null &&
                (_pairing?.forgetIfGone(pair.pairId) ?? false)) {
              if (mounted) state = null;
            }
          },
          onError: (Object e) {
            // Permission denied also means the pair is gone for us.
            if (kDebugMode) debugPrint('[Family] pair watch: ${e.runtimeType}');
          },
        );
  }

  void rename(String name) {
    _store.setPeerName(name);
    refresh();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final familyInboxProvider =
    StateNotifierProvider<FamilyInboxNotifier, List<InboxEntry>>((ref) {
      return FamilyInboxNotifier(ref.watch(familyLocalStoreProvider));
    });

class FamilyInboxNotifier extends StateNotifier<List<InboxEntry>> {
  final FamilyLocalStore _store;
  FamilyInboxNotifier(this._store) : super(_store.inbox());

  void refresh() {
    if (mounted) state = _store.inbox();
  }

  void markAllRead() {
    _store.markAllRead();
    refresh();
  }
}

/// Start-up work for the pairing demo, run once when the app starts and on
/// every resume: sign in anonymously, keep `devices/{uid}` current, create
/// the notification channel, and move waiting alerts into the inbox.
class FamilyStartup {
  FamilyStartup._();

  static bool _pushReady = false;
  static bool _pushListening = false;

  static Future<void> run(WidgetRef ref) async {
    final backend = ref.read(familyBackendProvider);
    if (backend == null) return;
    var step = 'sign-in';
    try {
      final uid = await backend.ensureSignedIn();
      if (uid == null) return;
      final push = ref.read(familyPushProvider);
      if (push != null && !_pushReady) {
        if (!_pushListening) {
          step = 'push init';
          await push.init(onAlert: () => unawaited(syncInbox(ref)));
          _pushListening = true;
        }
        step = 'push token';
        final token = await push.token();
        step = 'device token';
        if (token != null) await backend.registerDeviceToken(token);
        _pushReady = true;
        push.onTokenRefresh.listen(
          (t) => unawaited(
            backend.registerDeviceToken(t).catchError((Object _) {}),
          ),
        );
      }
      step = 'inbox';
      await syncInbox(ref);
    } catch (e) {
      if (kDebugMode) {
        final code = e is FirebaseException ? ' ${e.plugin}/${e.code}' : '';
        debugPrint('[Family] start-up ($step): ${e.runtimeType}$code');
      }
    }
  }

  static Future<void> syncInbox(WidgetRef ref) async {
    final alerts = ref.read(alertServiceProvider);
    if (alerts == null) return;
    try {
      final added = await alerts.syncInbox();
      if (added > 0) ref.read(familyInboxProvider.notifier).refresh();
    } catch (e) {
      if (kDebugMode) debugPrint('[Family] inbox sync: ${e.runtimeType}');
    }
  }
}

/// Call after a reviewed report is saved. Never throws: an alert that cannot
/// be sent must not break saving.
Future<AlertOutcome?> notifyFamilyOfSavedReport(
  WidgetRef ref,
  String docId,
) async {
  final alerts = ref.read(alertServiceProvider);
  if (alerts == null) return null;
  try {
    final outcome = await alerts.onReportSaved(docId);
    if (kDebugMode) {
      debugPrint(
        '[Family] alert: ${outcome.sent ? 'sent ${outcome.itemCount}' : outcome.skipped!.name}',
      );
    }
    return outcome;
  } catch (e) {
    if (kDebugMode) debugPrint('[Family] alert failed: ${e.runtimeType}');
    return null;
  }
}
