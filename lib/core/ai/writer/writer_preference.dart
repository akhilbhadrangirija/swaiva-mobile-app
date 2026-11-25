import '../../database/app_database.dart';

/// Who writes Ask answers, chosen in Privacy Center.
enum WriterPreference {
  /// Gemma on flagship phones with the model file, Gemini otherwise.
  auto('auto'),

  /// Gemma on this phone; Gemini only if Gemma cannot run.
  onDevice('ondevice'),

  /// Gemini via [CloudGateway]. Needs the `explain` consent; while that is
  /// off (or the cloud is unavailable) Gemma writes instead, if it can.
  cloud('cloud');

  final String value;
  const WriterPreference(this.value);

  static WriterPreference parse(String? value) => WriterPreference.values
      .firstWhere((p) => p.value == value, orElse: () => WriterPreference.auto);
}

/// Stored in `app_settings` on the phone (one owner per phone).
class WriterPreferenceStore {
  static const key = 'answer_writer';

  final AppDatabase db;
  WriterPreferenceStore(this.db);

  WriterPreference read() => WriterPreference.parse(db.getSetting(key));

  void save(WriterPreference preference) =>
      db.setSetting(key, preference.value);
}
