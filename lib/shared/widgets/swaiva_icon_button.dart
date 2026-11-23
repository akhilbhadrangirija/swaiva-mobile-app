import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Circular icon button matching `.icon-button` from the HTML reference:
/// 39x39 circular container, 1px border `rgba(202, 221, 239, 0.13)`, background `rgba(255, 255, 255, 0.035)`.
class SwaivaIconButton extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;

  const SwaivaIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.size = 39,
  });

  @override
  Widget build(BuildContext context) {
    Widget button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceGlass,
        border: Border.all(color: AppColors.borderLight, width: 1),
      ),
      child: Center(
        child: IconTheme(
          data: const IconThemeData(color: Color(0xFFBFD3E3), size: 18),
          child: icon,
        ),
      ),
    );

    if (onPressed != null) {
      button = Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: button,
        ),
      );
    }

    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }

    return button;
  }
}
