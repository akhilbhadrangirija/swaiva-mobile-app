import '../../../core/database/app_database.dart';
import '../../../core/database/models/profile_entry.dart';

/// The phone owner's profile (id 1; one owner per phone).
class ProfileRepository {
  /// Prototype setting holding the user's name (Privacy Center profile sheet).
  static const String legacySelfNameKey = 'user_profile_name';

  final AppDatabase db;
  ProfileRepository(this.db);

  List<ProfileEntry> profiles() => db.getProfiles();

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
