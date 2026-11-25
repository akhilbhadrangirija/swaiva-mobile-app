import 'package:flutter/foundation.dart';

import '../ai_engine_types.dart';
import '../writer/writer_selector.dart';
import 'citation_swapper.dart';
import 'fact.dart';
import 'fact_prompt_builder.dart';
import 'number_check.dart';
import 'sentence_splitter.dart';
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

/// A step of a streamed answer. [text] only ever holds checked sentences
/// with citations already swapped; when [isDone] it is the whole answer
/// (or the template answer, if [usedTemplate]).
class GroundedAnswerUpdate {
  final String text;
  final AiInferenceEngine engine;
  final List<Fact> cited;
  final bool isDone;
  final bool usedTemplate;
  final TemplateReason? reason;
  final Object? error;

  const GroundedAnswerUpdate({
    required this.text,
    required this.engine,
    required this.cited,
    required this.isDone,
    this.usedTemplate = false,
    this.reason,
    this.error,
  });

  factory GroundedAnswerUpdate.done(GroundedAnswer a) => GroundedAnswerUpdate(
    text: a.text,
    engine: a.engine,
    cited: a.cited,
    isDone: true,
    usedTemplate: a.usedTemplate,
    reason: a.reason,
    error: a.error,
  );
}

/// Checks a streamed reply sentence by sentence, with the same rules as
/// [GroundedAnswerer.check]: every number must be in the facts and every
/// cited id must be known. Sentences are held back until the first cited
/// one arrives, so nothing is shown from a reply that never cites a fact.
class _SentenceGate {
  final List<Fact> facts;
  final DateTime now;
  final String? Function(Fact)? marker;
  _SentenceGate(this.facts, this.now, this.marker);

  final _shown = StringBuffer();
  final _held = <String>[];
  final _labels = <String>{};
  final cited = <Fact>[];
  bool sawText = false;
  bool anyCitation = false;

  String get text => _shown.toString().trim();

  /// Null when [sentence] passes (it is then shown or held).
  TemplateReason? add(String sentence) {
    final body = sentence.trim();
    if (body.isEmpty) return null;
    sawText = true;
    final SwappedAnswer swapped;
    try {
      swapped = CitationSwapper.swap(
        body,
        facts,
        shownLabels: _labels,
        marker: marker,
      );
    } on CitationError {
      return TemplateReason.badCitation;
    }
    if (!NumberCheck.passes(body, facts, now: now)) {
      return TemplateReason.numberNotInFacts;
    }
    for (final f in swapped.cited) {
      if (!cited.contains(f)) cited.add(f);
    }
    if (CitationSwapper.hasCitation(body)) anyCitation = true;
    _held.add('${swapped.text}${SentenceSplitter.separatorOf(sentence)}');
    if (anyCitation) {
      _held.forEach(_shown.write);
      _held.clear();
    }
    return null;
  }

  /// Null when the finished reply passes as a whole.
  TemplateReason? finish() {
    if (!sawText) return TemplateReason.emptyReply;
    if (!anyCitation) return TemplateReason.noCitation;
    return null;
  }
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

  /// [marker]: see [CitationSwapper.swap].
  Future<GroundedAnswer> answer(
    WriterRequest request, {
    String? Function(Fact fact)? marker,
  }) async {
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
    final swapped = CitationSwapper.swap(
      reply,
      request.facts,
      shownLabels: <String>{},
      marker: marker,
    );
    return GroundedAnswer(
      text: swapped.text,
      engine: out.writer.engine,
      cited: swapped.cited,
      usedTemplate: false,
    );
  }

  /// [answer] while the writer works: each finished sentence is checked
  /// and then shown at once. If a sentence fails, the writer is stopped and
  /// the template answer replaces everything. The last update has
  /// `isDone`.
  Stream<GroundedAnswerUpdate> answerStream(
    WriterRequest request, {
    String? Function(Fact fact)? marker,
  }) async* {
    if (request.facts.isEmpty) {
      yield GroundedAnswerUpdate.done(
        _template(request.facts, TemplateReason.noFacts),
      );
      return;
    }
    final gate = _SentenceGate(request.facts, _now(), marker);
    var pending = '';
    AiInferenceEngine? engine;
    TemplateReason? failed;
    try {
      await for (final delta in selector.writeStream(request)) {
        engine = delta.writer.engine;
        final before = gate.text.length;
        final (sentences, rest) = SentenceSplitter.take(pending + delta.text);
        pending = rest;
        for (final s in sentences) {
          failed = gate.add(s);
          if (failed != null) break;
        }
        // Leaving the loop cancels the writer's stream (stops generation).
        if (failed != null) break;
        if (gate.text.length != before) {
          yield GroundedAnswerUpdate(
            text: gate.text,
            engine: engine,
            cited: List.unmodifiable(gate.cited),
            isDone: false,
          );
        }
      }
    } catch (e) {
      yield GroundedAnswerUpdate.done(
        _template(request.facts, TemplateReason.writerUnavailable, e),
      );
      return;
    }
    failed ??= gate.add(pending) ?? gate.finish();
    if (failed != null || engine == null) {
      yield GroundedAnswerUpdate.done(
        _template(request.facts, failed ?? TemplateReason.emptyReply),
      );
      return;
    }
    yield GroundedAnswerUpdate(
      text: gate.text,
      engine: engine,
      cited: gate.cited,
      isDone: true,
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
