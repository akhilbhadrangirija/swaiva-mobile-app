/// Supported AI Inference Engines across Swaiva's tiered execution matrix
enum AiInferenceEngine {
  builtInGeminiNano(
    displayName: 'Gemini Nano',
    badgeText: 'On-Device OS AI',
    isLocal: true,
    icon: 'sparkles',
    colorHex: 0xFF10B981, // Emerald green
  ),
  gemma4LiteRt(
    displayName: 'Gemma 4 (2B)',
    badgeText: 'On-Device LiteRT',
    isLocal: true,
    icon: 'memory',
    colorHex: 0xFF8B5CF6, // Purple
  ),
  deterministicEngine(
    displayName: 'Deterministic Engine',
    badgeText: 'Offline Rule-Based',
    isLocal: true,
    icon: 'verified_user',
    colorHex: 0xFF0284C7, // Medical blue
  ),
  cloudRelayGeminiFlash(
    displayName: 'Gemini Flash',
    badgeText: 'Cloud Relay (PII Scrubbed)',
    isLocal: false,
    icon: 'cloud',
    colorHex: 0xFFF59E0B, // Amber
  );

  final String displayName;
  final String badgeText;
  final bool isLocal;
  final String icon;
  final int colorHex;

  const AiInferenceEngine({
    required this.displayName,
    required this.badgeText,
    required this.isLocal,
    required this.icon,
    required this.colorHex,
  });

  static AiInferenceEngine fromString(String? val) {
    if (val == null) return AiInferenceEngine.deterministicEngine;
    return AiInferenceEngine.values.firstWhere(
      (e) => e.name == val || e.displayName == val,
      orElse: () => AiInferenceEngine.deterministicEngine,
    );
  }
}
