/// How a new report's rows are produced (spec flow 1, decision D-020).
enum ExtractionPath {
  /// Flagship: the prototype's on-device extraction, unchanged.
  onDevice,

  /// Everyday phone with `read_report` on: Gemini structures scrubbed text,
  /// the user reviews rows before saving.
  cloud,

  /// Everyday phone with `read_report` off (or cloud unavailable): the user
  /// enters rows by hand.
  manual,
}

class ExtractionRouter {
  ExtractionRouter._();

  static ExtractionPath choose({
    required bool isFlagship,
    required bool readReportGranted,
    required bool cloudReady,
  }) {
    if (isFlagship) return ExtractionPath.onDevice;
    if (readReportGranted && cloudReady) return ExtractionPath.cloud;
    return ExtractionPath.manual;
  }
}
