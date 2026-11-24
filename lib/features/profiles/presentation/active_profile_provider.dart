import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/models/profile_entry.dart';
import '../../vault/presentation/vault_providers.dart';
import '../data/profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(databaseProvider)),
);

/// The phone's owner. Since the pairing demo there is one owner per phone,
/// so this is always `ProfileIds.self`; profile-scoped services still take
/// the id so the DAO filter stays in place.
final activeProfileIdProvider = Provider<int>((ref) => ProfileIds.self);

/// The owner's profile row (1 row), refreshed after a rename.
final profilesProvider =
    StateNotifierProvider<ProfilesNotifier, List<ProfileEntry>>((ref) {
      return ProfilesNotifier(ref.watch(profileRepositoryProvider));
    });

class ProfilesNotifier extends StateNotifier<List<ProfileEntry>> {
  final ProfileRepository _repo;

  ProfilesNotifier(this._repo) : super(const []) {
    try {
      _repo.syncSelfNameFromLegacy();
    } catch (_) {}
    refresh();
  }

  void refresh() {
    try {
      state = _repo.profiles();
    } catch (_) {
      state = const [];
    }
  }

  void renameSelf(String name) {
    _repo.renameSelf(name);
    refresh();
  }
}

/// The owner's profile row, if loaded.
final activeProfileProvider = Provider<ProfileEntry?>((ref) {
  final id = ref.watch(activeProfileIdProvider);
  for (final p in ref.watch(profilesProvider)) {
    if (p.id == id) return p;
  }
  return null;
});
