import '../../../core/ai/grounding/citation_swapper.dart';
import '../../../core/ai/grounding/fact.dart';
import '../../../core/ai/grounding/fact_builder.dart';
import '../../../core/ai/grounding/fact_prompt_builder.dart';
import '../../../core/ai/grounding/grounded_answerer.dart';
import '../../../core/ai/writer/writer_selector.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../appointment_prep/domain/visit_brief_service.dart';

/// Up to three AI-written questions for the doctor (spec flow 4).
///
/// Same pipeline as answers: facts with ids → writer (Gemma on flagships,
/// Gemini with `visit_brief` consent elsewhere) → each line must cite facts
/// and contain only fact numbers → ids swapped for report name and date.
/// Lines that fail are dropped; any writer error means no AI questions.
class DoctorQuestions {
  static const int max = 3;

  final AppDatabase db;
  final WriterSelector selector;
  final DateTime Function() _now;

  DoctorQuestions({
    required this.db,
    required this.selector,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Facts for the brief: out-of-range results and the readings behind the
  /// out-of-range trends.
  List<Fact> factsFor(int profileId, VisitBriefData brief) {
    final obs = <ObservationEntry>[
      ...brief.abnormalObservations,
      for (final t in brief.abnormalTrends) ...[
        t.latestObservation,
        if (t.previousObservation != null) t.previousObservation!,
      ],
    ];
    final unique = {for (final o in obs) o.id: o}.values.toList();
    return FactBuilder.fromObservations(db, profileId, unique);
  }

  Future<List<String>> generate(int profileId, VisitBriefData brief) async {
    final facts = factsFor(profileId, brief);
    if (facts.isEmpty) return const [];
    final String reply;
    try {
      reply = (await selector.write(WriterRequest(
        purpose: ConsentPurpose.visitBrief,
        profileId: profileId,
        task: WriterTask.doctorQuestions,
        question: 'What should I ask my doctor about these results?',
        facts: facts,
      )))
          .text;
    } catch (_) {
      return const []; // consent off, not configured, model failed, offline
    }
    return parse(reply, facts, now: _now());
  }

  /// Keeps at most [max] lines that pass the shared checks, cited.
  static List<String> parse(String reply, List<Fact> facts, {DateTime? now}) {
    final out = <String>[];
    for (final raw in reply.split('\n')) {
      final line = raw.replaceFirst(RegExp(r'^\s*(?:[-*•]|\d+[.)])\s*'), '').trim();
      if (line.isEmpty) continue;
      if (GroundedAnswerer.check(line, facts, now: now) != null) continue;
      out.add(CitationSwapper.swap(line, facts).text);
      if (out.length == max) break;
    }
    return out;
  }
}
