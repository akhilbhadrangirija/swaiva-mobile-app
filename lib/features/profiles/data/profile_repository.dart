import '../../../core/database/app_database.dart';
import '../../../core/database/models/profile_entry.dart';

/// Profiles for this build: you (1) and at most one parent (2).
class ProfileRepository {
  static const String activeProfileKey = 'active_profile_id';

  /// Prototype setting holding the user's name (Privacy Center profile sheet).
  static const String legacySelfNameKey = 'user_profile_name';

  final AppDatabase db;
  ProfileRepository(this.db);

  List<ProfileEntry> profiles() => db.getProfiles();

  ProfileEntry? parent() => db.getProfile(ProfileIds.parent);

  /// The persisted active profile, falling back to self if the stored id is
  /// missing or no longer exists (e.g. after a vault wipe).
  int loadActiveProfileId() {
    final stored = int.tryParse(db.getSetting(activeProfileKey) ?? '');
    if (stored != null && db.getProfile(stored) != null) return stored;
    return ProfileIds.self;
  }

  void saveActiveProfileId(int id) {
    if (db.getProfile(id) == null) {
      throw ArgumentError('Unknown profile $id');
    }
    db.setSetting(activeProfileKey, '$id');
  }

  ProfileEntry addParent(String displayName) =>
      db.insertParentProfile(displayName);

  /// `profiles.display_name` is the source of truth for names. The prototype
  /// kept the user's name in `app_settings`; on first run after the upgrade
  /// that name is copied into profile 1, and later renames write both.
  void syncSelfNameFromLegacy() {
    final self = db.getProfile(ProfileIds.self);
    final legacy = db.getSetting(legacySelfNameKey)?.trim();
    if (self != null &&
        self.displayName == 'You' &&
        legacy != null &&
        legacy.isNotEmpty) {
      db.renameProfile(ProfileIds.self, legacy);
    }
  }

  void renameSelf(String name) {
    db.renameProfile(ProfileIds.self, name);
    db.setSetting(legacySelfNameKey, name.trim());
  }
}
