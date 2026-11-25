import '../../database/models/consent_record.dart';
import 'fact.dart';

/// What the writer is asked to produce.
enum WriterTask {
  /// Answer the user's question from the facts.
  answer,

  /// Up to three questions to ask the doctor (visit brief).
  doctorQuestions,

  /// A general health question that matched none of the person's records.
  /// No facts are given; the reply is labelled as general information.
  general,
}

/// Input to a writer: purpose, question and facts only.
class WriterRequest {
  final ConsentPurpose purpose;
  final int profileId;
  final WriterTask task;

  /// The user's question. De-identified before any cloud call.
  final String question;
  final List<Fact> facts;

  const WriterRequest({
    required this.purpose,
    required this.profileId,
    required this.task,
    required this.question,
    required this.facts,
  });
}

/// Builds the prompt text. Shared by BOTH writers so the on-device and cloud
/// paths see exactly the same instructions and facts; for the cloud path this
/// text is the whole payload.
class FactPromptBuilder {
  FactPromptBuilder._();

  static const String _rules =
      'You write short, plain-language text for a personal health records app.\n'
      'Rules:\n'
      '- Use ONLY the facts listed below. Do not use outside knowledge about the person.\n'
      '- Cite every fact you use with its id in square brackets, like [f1].\n'
      '- Do not write any number that is not in the facts.\n'
      '- Do not diagnose, and do not suggest treatment or medicine changes.\n'
      '- If the facts do not answer the question, say so in one sentence.\n';

  static const String _generalRules =
      'You answer general health questions for a personal health records app.\n'
      'Rules:\n'
      "- You cannot see the person's records. Never state, guess or comment on their own results.\n"
      '- Give widely accepted, educational information in plain language. Typical ranges are fine; say that each lab prints its own range.\n'
      '- Do not diagnose, and do not suggest starting, stopping or changing any medicine or dose.\n'
      '- For anything personal, suggest asking their doctor.\n'
      '- Answer in at most 5 sentences. Do not use square brackets.\n';

  static String build(WriterRequest request, {DateTime? now}) {
    if (request.task == WriterTask.general) {
      // No facts: the question is the only thing from the person.
      return '$_generalRules\n'
          'Purpose: ${request.purpose.value}\n'
          'Question: ${request.question.trim()}\n';
    }
    final b = StringBuffer(_rules);
    switch (request.task) {
      case WriterTask.answer:
        b.writeln('- Answer in at most 4 sentences.');
      case WriterTask.doctorQuestions:
        b.writeln(
          '- Write at most 3 questions the person could ask their doctor, '
          'one per line, each ending with the fact ids it is about.',
        );
      case WriterTask.general:
        break; // handled above
    }
    b.writeln();
    b.writeln('Purpose: ${request.purpose.value}');
    b.writeln('Question: ${request.question.trim()}');
    b.writeln('Facts:');
    if (request.facts.isEmpty) {
      b.writeln('(none)');
    } else {
      for (final f in request.facts) {
        b.writeln(f.promptLine(now: now));
      }
    }
    return b.toString();
  }
}
