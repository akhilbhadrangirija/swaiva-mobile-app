import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/grounding/general_answerer.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/features/qa/domain/models/structured_health_response.dart';

void main() {
  ChatMessageEntry msg(String content) => ChatMessageEntry(
    id: 'a',
    sessionId: 's',
    role: 'assistant',
    content: content,
    createdAt: 0,
  );

  test('a general answer is not called a summary of the reports', () {
    final r = StructuredHealthResponse.fromMessage(
      msg(
        '**${GeneralAnswerer.label}**\n\nFasting keeps food out of the result.',
      ),
    );
    expect(r.disclaimer, StructuredHealthResponse.generalDisclaimer);
  });

  test('a records answer keeps the reports disclaimer', () {
    final r = StructuredHealthResponse.fromMessage(
      msg('Your HbA1c was 5.9 %.'),
    );
    expect(r.disclaimer, contains('summary of your uploaded lab reports'));
  });
}
