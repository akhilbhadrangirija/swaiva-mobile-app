/// Cuts finished sentences off a streamed reply so each one can be checked
/// before it is shown.
class SentenceSplitter {
  SentenceSplitter._();

  static bool _isSpace(String c) =>
      c == ' ' || c == '\n' || c == '\t' || c == '\r';

  /// Finished sentences at the start of [buffer] (each with the whitespace
  /// after it) and the unfinished rest. A sentence ends at `.`, `?` or `!`
  /// followed by whitespace, or at a line break. Decimals ("5.9") and fact
  /// ids ("[f1].") do not end a sentence early.
  static (List<String>, String) take(String buffer) {
    final sentences = <String>[];
    var start = 0;
    var i = 0;
    while (i < buffer.length) {
      final c = buffer[i];
      final ends =
          c == '\n' ||
          ((c == '.' || c == '?' || c == '!') &&
              i + 1 < buffer.length &&
              _isSpace(buffer[i + 1]));
      if (!ends) {
        i++;
        continue;
      }
      var end = i + 1;
      while (end < buffer.length && _isSpace(buffer[end])) {
        end++;
      }
      sentences.add(buffer.substring(start, end));
      start = end;
      i = end;
    }
    return (sentences, buffer.substring(start));
  }

  /// The separator to keep after a sentence: its line breaks (at most two),
  /// otherwise one space.
  static String separatorOf(String sentence) {
    final trailing = sentence.substring(sentence.trimRight().length);
    final breaks = '\n'.allMatches(trailing).length;
    if (breaks == 0) return ' ';
    return breaks == 1 ? '\n' : '\n\n';
  }
}
