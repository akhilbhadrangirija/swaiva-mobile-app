import 'package:flutter/material.dart';

import '../../../../app/theme/swaiva_colors.dart';

/// The soft radial glow in the top-right corner behind Home and Records.
/// Place it first in a [Stack].
class HeroGlow extends StatelessWidget {
  const HeroGlow({super.key});

  @override
  Widget build(BuildContext context) {
    final glow = context.sw.heroGlow;
    return Positioned(
      top: -150,
      right: -150,
      child: IgnorePointer(
        child: Container(
          width: 380,
          height: 380,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [glow, glow.withValues(alpha: 0)],
              stops: const [0, 0.7],
            ),
          ),
        ),
      ),
    );
  }
}
