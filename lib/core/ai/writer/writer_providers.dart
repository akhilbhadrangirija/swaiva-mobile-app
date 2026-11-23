import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/consent/presentation/consent_providers.dart';
import '../../../features/vault/presentation/vault_providers.dart';
import '../../cloud/cloud_gateway.dart';
import '../../firebase/firebase_providers.dart';
import 'cloud_writer.dart';
import 'device_check.dart';
import 'on_device_writer.dart';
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

/// Chooses Gemma or Gemini per the device check, with fallback to cloud.
final writerSelectorProvider = Provider<WriterSelector>((ref) {
  return WriterSelector(
    device: ref.watch(deviceSpecSourceProvider),
    onDevice: ref.watch(onDeviceWriterProvider),
    cloud: CloudWriter(ref.watch(cloudGatewayProvider)),
  );
});
