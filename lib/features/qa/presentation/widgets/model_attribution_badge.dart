import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/ai/ai_engine_types.dart';

/// `.eng`: says who wrote an answer. Local tone for models on this phone,
/// cloud tone for Gemini, neutral for the rule-based template engine.
///
/// [isHeaderStyle] is the pill in the Ask header that opens "AI for Ask".
class ModelAttributionBadge extends StatelessWidget {
  final AiInferenceEngine engine;
  final int? latencyMs;
  final bool isHeaderStyle;

  /// One quiet line for the answer footer: icon, engine, where it ran.
  final bool compact;

  /// The writer chip at the top of an answer card: says where it ran.
  final bool chip;
  final VoidCallback? onTap;

  const ModelAttributionBadge({
    super.key,
    required this.engine,
    this.latencyMs,
    this.isHeaderStyle = false,
    this.compact = false,
    this.chip = false,
    this.onTap,
  });

  static (Color fg, Color bg, Color border) tonesOf(
    SwaivaColors c,
    AiInferenceEngine engine,
  ) {
    switch (engine) {
      case AiInferenceEngine.gemma4LiteRt:
      case AiInferenceEngine.builtInGeminiNano:
        return (c.localFg, c.localBg, c.localBorder);
      case AiInferenceEngine.cloudRelayGeminiFlash:
        return (c.cloudFg, c.cloudBg, c.cloudBorder);
      case AiInferenceEngine.deterministicEngine:
        return (c.neutralFg, c.neutralBg, c.line);
    }
  }

  static IconData iconOf(AiInferenceEngine engine) {
    switch (engine) {
      case AiInferenceEngine.gemma4LiteRt:
      case AiInferenceEngine.builtInGeminiNano:
        return Icons.memory_rounded;
      case AiInferenceEngine.cloudRelayGeminiFlash:
        return Icons.cloud_outlined;
      case AiInferenceEngine.deterministicEngine:
        return Icons.list_alt_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final (fg, bg, border) = tonesOf(c, engine);

    if (isHeaderStyle) {
      // Like `.pswitch`: a 39px pill; the tap target is padded to 44.
      final pill = Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: c.isLight ? null : Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(iconOf(engine), size: 14, color: fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${engine.displayName} · '
                '${engine.isLocal ? "Offline" : "Cloud"}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.chip.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: fg),
          ],
        ),
      );
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(widthFactor: 1, child: pill),
        ),
      );
    }

    if (chip) {
      final label = switch (engine) {
        AiInferenceEngine.cloudRelayGeminiFlash => 'Gemini · via Firebase',
        AiInferenceEngine.deterministicEngine => 'Template answer · no AI used',
        _ => '${engine.displayName} · on this phone',
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: c.isLight ? null : Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(iconOf(engine), size: 13, color: fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconOf(engine), size: 13, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '${engine.displayName} · ${engine.isLocal ? "On phone" : "Cloud"}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 11,
                color: c.textMuted,
              ),
            ),
          ),
        ],
      );
    }

    // In an answer: `.eng`, 4x8 padding, radius 9, 10px DM Mono.
    final latency = (latencyMs != null && latencyMs! > 0)
        ? ' · ${latencyMs}ms'
        : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconOf(engine), size: 13, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${engine.displayName} · ${engine.badgeText}$latency',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
