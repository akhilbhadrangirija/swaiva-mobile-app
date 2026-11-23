/// Relative dates for writer prompts (open point O4).
///
/// Absolute dates never reach a writer prompt or the cloud; the app swaps
/// citations back to the real report name and date locally.
///
/// Format: `today`, `1 day ago`, `N days ago` (< 14 days),
/// `N weeks ago` (< 8 weeks), `N months ago` (< 24 months), `N years ago`.
/// Future dates (clock skew, typos) read as `today`.
String relativeDate(DateTime observedAt, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final days = DateTime(ref.year, ref.month, ref.day)
      .difference(DateTime(observedAt.year, observedAt.month, observedAt.day))
      .inDays;
  if (days <= 0) return 'today';
  if (days < 14) return days == 1 ? '1 day ago' : '$days days ago';
  if (days < 56) {
    final w = days ~/ 7;
    return '$w weeks ago';
  }
  var months =
      (ref.year - observedAt.year) * 12 + (ref.month - observedAt.month);
  if (ref.day < observedAt.day) months -= 1;
  if (months < 2) months = 2; // 56+ days is at least ~2 months
  if (months < 24) return '$months months ago';
  final years = months ~/ 12;
  return years == 1 ? '1 year ago' : '$years years ago';
}
