import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/consent/presentation/consent_providers.dart';
import '../../../features/vault/presentation/vault_providers.dart';
import '../../cloud/cloud_gateway.dart';
import '../../firebase/firebase_providers.dart';
import '../grounding/general_answerer.dart';
import '../grounding/grounded_answerer.dart';
import 'cloud_writer.dart';
import 'device_check.dart';
import 'on_device_writer.dart';
import 'writer_preference.dart';
import 'writer_selector.dart';

/// The single gateway instance (its queue serialises all cloud calls).
final cloudGatewayProvider = Provider<CloudGateway>((ref) {
  return CloudGateway(
    db: ref.watch(databaseProvider),
    consents: ref.watch(consentRepositoryProvider),
    availability: ref.watch(cloudAvailabilityProvider),
    config: ref.watch(cloudConfigSourceProvider),
  );
});

final deviceSpecSourceProvider = Provider<DeviceSpecSource>(
  (ref) => PlatformDeviceSpecSource(),
);

final onDeviceWriterProvider = Provider<OnDeviceWriter>(
  (ref) => OnDeviceWriter(),
);

final writerPreferenceStoreProvider = Provider<WriterPreferenceStore>(
  (ref) => WriterPreferenceStore(ref.watch(databaseProvider)),
);

/// Who writes answers (Privacy Center). Saved by [WriterPreferenceNotifier].
final writerPreferenceProvider =
    StateNotifierProvider<WriterPreferenceNotifier, WriterPreference>(
      (ref) => WriterPreferenceNotifier(ref.watch(writerPreferenceStoreProvider)),
    );

class WriterPreferenceNotifier extends StateNotifier<WriterPreference> {
  final WriterPreferenceStore _store;
  WriterPreferenceNotifier(this._store) : super(_store.read());

  void set(WriterPreference preference) {
    _store.save(preference);
    state = preference;
  }
}

/// Chooses Gemma or Gemini (build override, then the Privacy Center choice,
/// then the device check), with fallback.
final writerSelectorProvider = Provider<WriterSelector>((ref) {
  return WriterSelector(
    device: ref.watch(deviceSpecSourceProvider),
    onDevice: ref.watch(onDeviceWriterProvider),
    cloud: CloudWriter(ref.watch(cloudGatewayProvider)),
    // Read at call time, so changing it keeps the loaded model.
    preference: () => ref.read(writerPreferenceProvider),
  );
});

/// Shared write-and-check pipeline used by Ask and the visit brief.
final groundedAnswererProvider = Provider<GroundedAnswerer>(
  (ref) => GroundedAnswerer(ref.watch(writerSelectorProvider)),
);

/// Ask's answers to questions that match none of the records (D-031).
final generalAnswererProvider = Provider<GeneralAnswerer>(
  (ref) => GeneralAnswerer(ref.watch(writerSelectorProvider)),
);

/// Whether this phone takes the flagship path (honours SWAIVA_AI_PATH).
final isFlagshipProvider = FutureProvider<bool>((ref) async {
  if (kAiPathOverride == 'cloud') return false;
  if (kAiPathOverride == 'ondevice') return true;
  return ref.watch(writerSelectorProvider).isFlagship();
});
