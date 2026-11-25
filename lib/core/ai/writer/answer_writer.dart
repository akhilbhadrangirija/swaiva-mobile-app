import '../ai_engine_types.dart';
import '../grounding/fact_prompt_builder.dart';

/// Where the writer runs.
enum AiPath { onDevice, cloud }

/// Turns facts into words. Writers only phrase; every number and citation
/// comes from code, and the shared checks (number check, citation swap) run
/// on whatever a writer returns.
abstract class AnswerWriter {
  AiPath get path;

  /// For the attribution badge.
  AiInferenceEngine get engine;

  Future<String> write(WriterRequest request);

  /// The same reply as [write], as text pieces in order while it is
  /// written. Callers check each finished sentence before showing it.
  Stream<String> writeStream(WriterRequest request);
}

/// The on-device model could not be loaded or run; callers fall back to the
/// cloud writer.
class OnDeviceUnavailable implements Exception {
  final String reason;
  OnDeviceUnavailable(this.reason);
  @override
  String toString() => 'OnDeviceUnavailable($reason)';
}
