import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/normalizer/biomarker_dictionary.dart';
import '../../../core/security/encrypted_vault.dart';
import '../../../core/security/keystore_provider.dart';
import '../../profiles/presentation/active_profile_provider.dart';
import '../data/document_vault_repository.dart';

/// Database provider (overridable in tests with in-memory instance)
final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'databaseProvider must be initialized or overridden',
  );
});

/// Keystore provider
final keystoreProvider = Provider<KeystoreProvider>((ref) {
  return KeystoreProvider();
});

/// Encrypted vault provider
final encryptedVaultProvider = Provider<EncryptedVault>((ref) {
  final keystore = ref.watch(keystoreProvider);
  return EncryptedVault(keystoreProvider: keystore);
});

/// Document vault repository provider
final documentVaultRepositoryProvider = Provider<DocumentVaultRepository>((
  ref,
) {
  final db = ref.watch(databaseProvider);
  final vault = ref.watch(encryptedVaultProvider);
  final profileId = ref.watch(activeProfileIdProvider);
  return DocumentVaultRepository(db: db, vault: vault, profileId: profileId);
});

/// State notifier for document filter chip
final selectedFilterChipProvider = StateProvider<String>((ref) => 'All');

/// State provider for abnormal-only toggle
final abnormalOnlyFilterProvider = StateProvider<bool>((ref) => false);

/// State notifier managing the reactive list of documents in the timeline
class DocumentListNotifier extends StateNotifier<List<DocumentEntry>> {
  final DocumentVaultRepository _repo;
  final Ref _ref;

  DocumentListNotifier(this._repo, this._ref) : super([]) {
    refresh();
  }

  void refresh() {
    // A profile switch (or wipe) during an await disposes this notifier.
    if (!mounted) return;
    final filter = _ref.read(selectedFilterChipProvider);
    final abnormalOnly = _ref.read(abnormalOnlyFilterProvider);
    state = _repo.getDocuments(filterType: filter, abnormalOnly: abnormalOnly);
  }

  Future<DocumentEntry> ingestBytes({
    required List<int> bytes,
    required String title,
    required String mimeType,
    DocType docType = DocType.labReport,
    String? providerName,
    int? reportDate,
  }) async {
    final doc = await _repo.ingestBytes(
      bytes: bytes,
      title: title,
      mimeType: mimeType,
      docType: docType,
      providerName: providerName,
      reportDate: reportDate,
    );
    refresh();
    return doc;
  }

  Future<void> deleteDocument(String docId) async {
    await _repo.deleteDocument(docId);
    refresh();
  }

  Future<void> wipeVault() async {
    await _repo.wipeVault();
    // The wipe removes the parent profile; fall back to self.
    _ref.read(activeProfileIdProvider.notifier).resetToSelf();
    _ref.read(profilesProvider.notifier).refresh();
    refresh();
  }

  Future<void> seedDemoData() async {
    await _repo.seedDemoData();
    // The seed also creates the parent profile.
    if (!mounted) return;
    _ref.read(profilesProvider.notifier).refresh();
    refresh();
  }
}

final biomarkerDictionaryProvider = FutureProvider<BiomarkerDictionary>((
  ref,
) async {
  return BiomarkerDictionary.loadFromAsset();
});

final documentListProvider =
    StateNotifierProvider<DocumentListNotifier, List<DocumentEntry>>((ref) {
      final repo = ref.watch(documentVaultRepositoryProvider);
      return DocumentListNotifier(repo, ref);
    });
