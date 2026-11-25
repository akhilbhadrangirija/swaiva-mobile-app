import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/migrations.dart';

void main() {
  test('a vault wipe forgets the family pair and personal settings', () {
    final db = AppDatabase.openInMemory();
    db.saveFamilyPair(
      pairId: 'pair-hash',
      peerUid: 'peer',
      role: 'inviter',
      pairedAt: 1,
    );
    db.setFamilyPeerName('Asha');
    db.setSetting('user_profile_name', 'Alex');
    db.setSetting('user_profile_age', '34');
    db.setSetting('user_profile_sex', 'Male');
    db.setSetting(Migrator.vaultOrphansKey, '["docs/a.enc"]');
    db.setSetting('has_completed_onboarding', 'true');
    db.setSetting('appearance', 'light');

    db.wipeAllData();

    expect(db.getFamilyPair(), isNull);
    for (final key in AppDatabase.wipedSettingKeys) {
      expect(db.getSetting(key), isNull, reason: key);
    }
    // Not personal: kept so the app does not re-run onboarding.
    expect(db.getSetting('has_completed_onboarding'), 'true');
    expect(db.getSetting('appearance'), 'light');
  });
}
