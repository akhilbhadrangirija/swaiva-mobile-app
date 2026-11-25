import 'package:flutter/material.dart';

import '../../app/theme/swaiva_colors.dart';

/// `.icon-button`: 39px circle with a hairline on dark; 44px filled circle
/// on light. The tap target is at least 44px either way.
class SwaivaIconButton extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double? size;

  const SwaivaIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.size,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final d = size ?? (c.isLight ? 44.0 : 39.0);
    Widget button = Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.isLight ? c.sheet : c.tile,
        border: c.isLight ? null : Border.all(color: c.line),
      ),
      child: Center(
        child: IconTheme(
          data: IconThemeData(
            color: c.isLight ? c.text : c.textSoft,
            size: 18,
          ),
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
    button = SizedBox(
      width: d < 44 ? 44 : d,
      height: d < 44 ? 44 : d,
      child: Center(child: button),
    );
    if (tooltip != null) button = Tooltip(message: tooltip!, child: button);
    return Semantics(button: true, label: tooltip, child: button);
  }
}
