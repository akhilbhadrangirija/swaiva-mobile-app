import 'package:flutter/foundation.dart';

import '../grounding/fact_prompt_builder.dart';
import 'answer_writer.dart';
import 'cloud_writer.dart';
import 'device_check.dart';
import 'on_device_writer.dart';

/// Debug/testing override: `--dart-define=SWAIVA_AI_PATH=cloud|ondevice`.
/// Default `auto` uses the device check.
const String kAiPathOverride = String.fromEnvironment(
  'SWAIVA_AI_PATH',
  defaultValue: 'auto',
);

/// What actually wrote a reply.
class WriterOutput {
  final String text;
  final AnswerWriter writer;

  /// True when the on-device writer failed and the cloud writer was used.
  final bool fellBack;
  const WriterOutput(this.text, this.writer, {this.fellBack = false});
}

/// Picks the writer: Gemma on flagships with a verified model file,
/// otherwise Gemini. If Gemma fails to load or run, it is marked unavailable
/// for this session and the cloud writer is used instead.
class WriterSelector {
  final DeviceSpecSource device;
  final OnDeviceWriter onDevice;
  final CloudWriter cloud;
  final String override;

  bool _onDeviceFailed = false;
  bool? _isFlagship;

  WriterSelector({
    required this.device,
    required this.onDevice,
    required this.cloud,
    this.override = kAiPathOverride,
  });

  bool get onDeviceFailed => _onDeviceFailed;

  Future<bool> isFlagship() async =>
      _isFlagship ??= DeviceCheck.isFlagship(await device.read());

  /// The writer that will be tried first.
  Future<AnswerWriter> select() async {
    if (override == 'cloud' || _onDeviceFailed) return cloud;
    final wantOnDevice = override == 'ondevice' || await isFlagship();
    if (!wantOnDevice) return cloud;
    try {
      await onDevice.ensureLoaded();
      return onDevice;
    } on OnDeviceUnavailable catch (e) {
      if (kDebugMode) debugPrint('[WriterSelector] Gemma unavailable: $e');
      _onDeviceFailed = true;
      return cloud;
    }
  }

  /// Writes with the selected writer, falling back to cloud if the
  /// on-device model fails mid-way. Cloud errors (consent off, not
  /// configured, payload rejected) propagate so the caller shows the
  /// template answer.
  Future<WriterOutput> write(WriterRequest request) async {
    final writer = await select();
    if (kDebugMode) {
      // Debug builds only: which writer runs. No question or facts.
      debugPrint('[WriterSelector] ${writer.path.name} '
          '(override $override, onDeviceFailed $_onDeviceFailed)');
    }
    if (writer.path == AiPath.cloud) {
      return WriterOutput(await cloud.write(request), cloud,
          fellBack: _onDeviceFailed);
    }
    try {
      return WriterOutput(await writer.write(request), writer);
    } on OnDeviceUnavailable catch (e) {
      if (kDebugMode) debugPrint('[WriterSelector] Gemma failed: $e');
      _onDeviceFailed = true;
      return WriterOutput(await cloud.write(request), cloud, fellBack: true);
    }
  }
}
