import 'package:flutter/foundation.dart';

import '../../cloud/cloud_gateway.dart';
import '../ai_engine_types.dart';
import '../grounding/fact_prompt_builder.dart';
import 'answer_writer.dart';
import 'cloud_writer.dart';
import 'device_check.dart';
import 'on_device_writer.dart';
import 'writer_preference.dart';

/// Debug/testing override: `--dart-define=SWAIVA_AI_PATH=cloud|ondevice`.
/// Default `auto` uses the Privacy Center choice, then the device check.
const String kAiPathOverride = String.fromEnvironment(
  'SWAIVA_AI_PATH',
  defaultValue: 'auto',
);

/// What actually wrote a reply.
class WriterOutput {
  final String text;
  final AnswerWriter writer;

  /// True when the first-choice writer could not run and another was used.
  final bool fellBack;
  const WriterOutput(this.text, this.writer, {this.fellBack = false});
}

/// One piece of a streamed reply and the writer that produced it.
class WriterDelta {
  final String text;
  final AnswerWriter writer;
  const WriterDelta(this.text, this.writer);
}

/// Picks the writer from the build override, then the Privacy Center choice
/// ([WriterPreference]), then the device check: Gemma on flagships with a
/// verified model file, otherwise Gemini.
///
/// - If Gemma fails to load or run, it is marked unavailable for this session
///   and Gemini is used instead.
/// - If the user chose Gemini but the call is blocked before anything is sent
///   (consent off, cloud switched off or not configured), Gemma writes
///   instead when this phone can run it.
class WriterSelector {
  final DeviceSpecSource device;
  final OnDeviceWriter onDevice;
  final CloudWriter cloud;
  final String override;
  final WriterPreference Function() _preference;

  bool _onDeviceFailed = false;
  bool? _isFlagship;

  WriterSelector({
    required this.device,
    required this.onDevice,
    required this.cloud,
    this.override = kAiPathOverride,
    WriterPreference Function()? preference,
  }) : _preference = preference ?? (() => WriterPreference.auto);

  bool get onDeviceFailed => _onDeviceFailed;

  /// The choice in effect: the build override wins over Privacy Center.
  WriterPreference get preference => switch (override) {
    'cloud' => WriterPreference.cloud,
    'ondevice' => WriterPreference.onDevice,
    _ => _preference(),
  };

  Future<bool> isFlagship() async =>
      _isFlagship ??= DeviceCheck.isFlagship(await device.read());

  /// The writer that will be tried first.
  Future<AnswerWriter> select() async {
    final pref = preference;
    if (pref == WriterPreference.cloud || _onDeviceFailed) return cloud;
    final wantOnDevice =
        pref == WriterPreference.onDevice || await isFlagship();
    if (!wantOnDevice) return cloud;
    return await _loadOnDevice() ? onDevice : cloud;
  }

  Future<bool> _loadOnDevice() async {
    if (_onDeviceFailed) return false;
    try {
      await onDevice.ensureLoaded();
      return true;
    } on OnDeviceUnavailable catch (e) {
      if (kDebugMode) debugPrint('[WriterSelector] Gemma unavailable: $e');
      _onDeviceFailed = true;
      return false;
    }
  }

  /// Gemini was chosen in Privacy Center but blocked before sending: use
  /// Gemma if this phone would run it anyway. Never for the build override,
  /// which exists to test the cloud path.
  Future<bool> _gemmaInsteadOfBlockedCloud() async =>
      override != 'cloud' &&
      _preference() == WriterPreference.cloud &&
      await isFlagship() &&
      await _loadOnDevice();

  /// Who will write the next answer, for the Ask header: Gemma when it is
  /// the choice and its model file is verified, else Gemini when the cloud
  /// is set up and switched on, else Gemma if it can still run, else the
  /// template answer. Does not load the model.
  Future<AiInferenceEngine> expectedEngine() async {
    final pref = preference;
    final gemmaReady =
        !_onDeviceFailed && await onDevice.modelFile.isVerified();
    final wantsGemma = pref != WriterPreference.cloud &&
        (pref == WriterPreference.onDevice || await isFlagship());
    if (wantsGemma && gemmaReady) return onDevice.engine;
    final gateway = cloud.gateway;
    if (gateway.availability.isReady && gateway.config.current.cloudEnabled) {
      return cloud.engine;
    }
    if (gemmaReady && await isFlagship()) return onDevice.engine;
    return AiInferenceEngine.deterministicEngine;
  }

  /// Writes with the selected writer, falling back as described on the
  /// class. Other cloud errors propagate so the caller shows the template
  /// answer.
  Future<WriterOutput> write(WriterRequest request) async {
    final writer = await select();
    _logChoice(writer);
    if (writer.path == AiPath.cloud) {
      try {
        return WriterOutput(
          await cloud.write(request),
          cloud,
          fellBack: _onDeviceFailed,
        );
      } on CloudCallBlocked catch (e) {
        if (!await _gemmaInsteadOfBlockedCloud()) rethrow;
        if (kDebugMode) debugPrint('[WriterSelector] Gemini blocked: $e');
        return WriterOutput(
          await onDevice.write(request),
          onDevice,
          fellBack: true,
        );
      }
    }
    try {
      return WriterOutput(await writer.write(request), writer);
    } on OnDeviceUnavailable catch (e) {
      if (kDebugMode) debugPrint('[WriterSelector] Gemma failed: $e');
      _onDeviceFailed = true;
      return WriterOutput(await cloud.write(request), cloud, fellBack: true);
    }
  }

  /// [write] as a stream of pieces, tagged with the writer producing them.
  /// Falls back the same way, but only before the first piece: once text
  /// has been produced, an error ends the stream (the caller shows the
  /// template answer).
  Stream<WriterDelta> writeStream(WriterRequest request) async* {
    final writer = await select();
    _logChoice(writer);
    var started = false;
    if (writer.path == AiPath.cloud) {
      try {
        await for (final piece in cloud.writeStream(request)) {
          started = true;
          yield WriterDelta(piece, cloud);
        }
        return;
      } on CloudCallBlocked catch (e) {
        if (started || !await _gemmaInsteadOfBlockedCloud()) rethrow;
        if (kDebugMode) debugPrint('[WriterSelector] Gemini blocked: $e');
      }
      await for (final piece in onDevice.writeStream(request)) {
        yield WriterDelta(piece, onDevice);
      }
      return;
    }
    try {
      await for (final piece in writer.writeStream(request)) {
        started = true;
        yield WriterDelta(piece, writer);
      }
    } on OnDeviceUnavailable catch (e) {
      if (kDebugMode) debugPrint('[WriterSelector] Gemma failed: $e');
      _onDeviceFailed = true;
      if (started) rethrow;
      await for (final piece in cloud.writeStream(request)) {
        yield WriterDelta(piece, cloud);
      }
    }
  }

  void _logChoice(AnswerWriter writer) {
    if (kDebugMode) {
      // Debug builds only: which writer runs. No question or facts.
      debugPrint(
        '[WriterSelector] ${writer.path.name} '
        '(preference ${preference.value}, onDeviceFailed $_onDeviceFailed)',
      );
    }
  }
}
