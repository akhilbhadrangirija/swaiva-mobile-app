import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/ai/ai_engine_types.dart';

/// Visual badge displaying the active or generating AI engine.
/// Provides transparency on whether inference ran on-device or via cloud relay.
class ModelAttributionBadge extends StatelessWidget {
  final AiInferenceEngine engine;
  final int? latencyMs;
  final bool isHeaderStyle;
  final bool onPaper;
  final VoidCallback? onTap;

  const ModelAttributionBadge({
    super.key,
    required this.engine,
    this.latencyMs,
    this.isHeaderStyle = false,
    this.onPaper = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color effectiveColor;
    if (onPaper) {
      switch (engine) {
        case AiInferenceEngine.deterministicEngine:
          effectiveColor = const Color(0xFF0C5D8F);
          break;
        case AiInferenceEngine.builtInGeminiNano:
          effectiveColor = const Color(0xFF0F7652);
          break;
        case AiInferenceEngine.gemma4LiteRt:
          effectiveColor = const Color(0xFF6D28D9);
          break;
        case AiInferenceEngine.cloudRelayGeminiFlash:
          effectiveColor = const Color(0xFFB45309);
          break;
      }
    } else {
      effectiveColor = Color(engine.colorHex);
    }

    if (isHeaderStyle) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: effectiveColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: effectiveColor.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: effectiveColor,
                  boxShadow: [
                    BoxShadow(
                      color: effectiveColor.withValues(alpha: 0.6),
                      blurRadius: 4,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                '${engine.displayName} · ${engine.isLocal ? "Offline" : "Cloud"}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: effectiveColor,
                ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // In-message bubble badge
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: onPaper ? 0.08 : 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: effectiveColor.withValues(alpha: onPaper ? 0.20 : 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            engine.isLocal ? Icons.offline_bolt_rounded : Icons.cloud_done_rounded,
            size: 11,
            color: effectiveColor,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              engine.displayName,
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: effectiveColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '• ${engine.badgeText}',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 9,
              fontWeight: onPaper ? FontWeight.w600 : FontWeight.normal,
              color: onPaper ? const Color(0xFF334E68) : effectiveColor.withValues(alpha: 0.85),
            ),
          ),
          if (latencyMs != null && latencyMs! > 0) ...[
            const SizedBox(width: 4),
            Text(
              '• ${latencyMs}ms',
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 8.5,
                color: onPaper ? const Color(0xFF334E68) : AppColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
