import 'package:flutter/foundation.dart';

import '../ai_engine_types.dart';
import '../writer/writer_selector.dart';
import 'citation_swapper.dart';
import 'fact.dart';
import 'fact_prompt_builder.dart';
import 'number_check.dart';
import 'template_answer.dart';

/// Why the template answer was shown instead of a writer's reply.
enum TemplateReason {
  noFacts,
  writerUnavailable,
  numberNotInFacts,
  badCitation,
  noCitation,
  emptyReply,
}

class GroundedAnswer {
  final String text;
  final AiInferenceEngine engine;
  final List<Fact> cited;
  final bool usedTemplate;
  final TemplateReason? reason;

  /// The writer error, when one was caught (e.g. consent not answered).
  final Object? error;

  const GroundedAnswer({
    required this.text,
    required this.engine,
    required this.cited,
    required this.usedTemplate,
    this.reason,
    this.error,
  });
}

/// The shared write-and-check step for BOTH writers (spec flow 3): the
/// writer gets only facts and the question, must cite fact ids, every number
/// must exist in the facts, and ids are swapped for report name and date.
/// Anything else falls back to the template answer built from the facts.
class GroundedAnswerer {
  final WriterSelector selector;
  final DateTime Function() _now;

  GroundedAnswerer(this.selector, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  Future<GroundedAnswer> answer(WriterRequest request) async {
    if (request.facts.isEmpty) {
      return _template(request.facts, TemplateReason.noFacts);
    }
    final WriterOutput out;
    try {
      out = await selector.write(request);
    } catch (e) {
      return _template(request.facts, TemplateReason.writerUnavailable, e);
    }
    final reply = out.text.trim();
    final reason = check(reply, request.facts, now: _now());
    if (reason != null) return _template(request.facts, reason);
    final swapped = CitationSwapper.swap(reply, request.facts);
    return GroundedAnswer(
      text: swapped.text,
      engine: out.writer.engine,
      cited: swapped.cited,
      usedTemplate: false,
    );
  }

  /// Null when [reply] passes every check.
  static TemplateReason? check(
    String reply,
    List<Fact> facts, {
    DateTime? now,
  }) {
    if (reply.isEmpty) return TemplateReason.emptyReply;
    if (!CitationSwapper.hasCitation(reply)) return TemplateReason.noCitation;
    try {
      CitationSwapper.swap(reply, facts);
    } on CitationError {
      return TemplateReason.badCitation;
    }
    if (!NumberCheck.passes(reply, facts, now: now)) {
      return TemplateReason.numberNotInFacts;
    }
    return null;
  }

  GroundedAnswer _template(
    List<Fact> facts,
    TemplateReason reason, [
    Object? error,
  ]) {
    if (kDebugMode) {
      // Debug builds only: why the writer's reply was not used. Reason and
      // error only, never the facts or the reply.
      debugPrint(
        '[GroundedAnswerer] template: ${reason.name}'
        '${error == null ? '' : ' (${error.runtimeType}: $error)'}',
      );
    }
    return _templateAnswer(facts, reason, error);
  }

  GroundedAnswer _templateAnswer(
    List<Fact> facts,
    TemplateReason reason,
    Object? error,
  ) => GroundedAnswer(
    text: TemplateAnswer.build(facts),
    engine: AiInferenceEngine.deterministicEngine,
    cited: facts.where((f) => f.computedLabel == null).toList(),
    usedTemplate: true,
    reason: reason,
    error: error,
  );
}
