import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// What the device check needs to know about the phone.
@immutable
class DeviceSpec {
  final bool isAndroid;
  final int sdkInt;
  final List<String> supportedAbis;
  final int ramMb;

  const DeviceSpec({
    required this.isAndroid,
    required this.sdkInt,
    required this.supportedAbis,
    required this.ramMb,
  });

  static const DeviceSpec unknown = DeviceSpec(
    isAndroid: false,
    sdkInt: 0,
    supportedAbis: [],
    ramMb: 0,
  );
}

/// Flagship rule (open point O3, accepted default):
/// Android 11+ (SDK 30), arm64-v8a, and an 8 GB-class phone. Android reports
/// usable RAM, so an 8 GB phone shows ~7.2–7.7 GB; the threshold is 7 GiB.
/// The Gemma file must also be present and verified (checked separately).
class DeviceCheck {
  DeviceCheck._();
  static const int minSdk = 30;
  static const int minRamMb = 7 * 1024;

  static bool isFlagship(DeviceSpec d) =>
      d.isAndroid &&
      d.sdkInt >= minSdk &&
      d.supportedAbis.contains('arm64-v8a') &&
      d.ramMb >= minRamMb;
}

/// Reads [DeviceSpec] from the platform.
abstract class DeviceSpecSource {
  Future<DeviceSpec> read();
}

class PlatformDeviceSpecSource implements DeviceSpecSource {
  @override
  Future<DeviceSpec> read() async {
    try {
      if (!Platform.isAndroid) return DeviceSpec.unknown;
      final info = await DeviceInfoPlugin().androidInfo;
      return DeviceSpec(
        isAndroid: true,
        sdkInt: info.version.sdkInt,
        supportedAbis: info.supportedAbis,
        ramMb: info.physicalRamSize,
      );
    } catch (_) {
      return DeviceSpec.unknown;
    }
  }
}
