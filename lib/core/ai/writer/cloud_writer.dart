import '../../cloud/cloud_gateway.dart';
import '../ai_engine_types.dart';
import '../grounding/fact_prompt_builder.dart';
import 'answer_writer.dart';

/// Writer on everyday phones: Gemini via [CloudGateway], which enforces
/// consent, the payload guard and the send log.
class CloudWriter implements AnswerWriter {
  final CloudGateway gateway;
  CloudWriter(this.gateway);

  @override
  AiPath get path => AiPath.cloud;

  @override
  AiInferenceEngine get engine => AiInferenceEngine.cloudRelayGeminiFlash;

  @override
  Future<String> write(WriterRequest request) => gateway.write(request);

  @override
  Stream<String> writeStream(WriterRequest request) =>
      gateway.writeStream(request);
}
