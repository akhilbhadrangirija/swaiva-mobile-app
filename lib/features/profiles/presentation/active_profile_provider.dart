import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/models/profile_entry.dart';
import '../../vault/presentation/vault_providers.dart';
import '../data/profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(databaseProvider)),
);

/// The profile whose timeline, answers and visit brief are shown. Every
/// profile-scoped provider watches this, so switching rebuilds them with the
/// new id. Persisted across launches.
final activeProfileIdProvider =
    StateNotifierProvider<ActiveProfileNotifier, int>((ref) {
      return ActiveProfileNotifier(ref.watch(profileRepositoryProvider));
    });

class ActiveProfileNotifier extends StateNotifier<int> {
  final ProfileRepository _repo;

  ActiveProfileNotifier(this._repo) : super(_initial(_repo));

  static int _initial(ProfileRepository repo) {
    try {
      return repo.loadActiveProfileId();
    } catch (_) {
      return ProfileIds.self;
    }
  }

  void select(int profileId) {
    if (profileId == state) return;
    _repo.saveActiveProfileId(profileId);
    state = profileId;
  }

  /// Falls back to self, e.g. after a vault wipe removed the parent.
  void resetToSelf() {
    _repo.saveActiveProfileId(ProfileIds.self);
    state = ProfileIds.self;
  }
}

/// All profiles (1 or 2 rows), refreshed after adding a parent.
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

  ProfileEntry addParent(String displayName) {
    final parent = _repo.addParent(displayName);
    refresh();
    return parent;
  }

  void renameSelf(String name) {
    _repo.renameSelf(name);
    refresh();
  }
}

/// The active profile's row, if loaded.
final activeProfileProvider = Provider<ProfileEntry?>((ref) {
  final id = ref.watch(activeProfileIdProvider);
  final all = ref.watch(profilesProvider);
  for (final p in all) {
    if (p.id == id) return p;
  }
  return null;
});
