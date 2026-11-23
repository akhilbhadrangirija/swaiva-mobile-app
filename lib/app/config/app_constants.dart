/// Application-wide constants, file paths, and non-SaMD disclaimers.
class AppConstants {
  AppConstants._();

  static const String appName = 'Swaiva';
  static const String appTagline = 'Source-Cited Personal Health Memory';
  static const String appVersion = '1.0.0 (Phase 1)';

  // Database
  static const String dbName = 'swaiva_vault.db';

  // Assets
  static const String biomarkerDictionaryPath =
      'assets/data/biomarker_dictionary.json';

  // Security & Locks
  static const int biometricLockTimeoutSeconds = 60;
  static const String masterKeyAlias = 'swaiva_master_key';
  static const String biometricLockEnabledKey = 'swaiva_biometric_lock_enabled';

  // Cloud Relay
  static const String cloudRelayBaseUrl = 'https://relay.swaiva.internal';
  static const String cloudRelayReasonPath = '/v1/reason';
  static const int maxOutboundPayloadBytes = 32768; // 32 KB limit

  // Non-SaMD Educational Disclaimers (Non-Negotiable)
  static const String generalSafetyDisclaimer =
      'Swaiva organizes and explains your uploaded medical records for personal educational purposes. '
      'It does not provide medical diagnoses, treatment decisions, or clinical advice. '
      'Always consult a qualified healthcare provider regarding your health conditions.';

  static const String groundedQaDisclaimer =
      'This summary organizes facts verbatim from your uploaded records. It is not medical advice.';
}
