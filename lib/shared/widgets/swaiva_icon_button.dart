import 'package:flutter/material.dart';

import '../../app/theme/swaiva_colors.dart';

/// Round header button (the bell): a 40px card-coloured circle with a
/// hairline, same in both themes. The tap target is at least 44px.
/// [badge] draws the unread dot on its top-right.
class SwaivaIconButton extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double? size;
  final bool badge;

  const SwaivaIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.size,
    this.badge = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final d = size ?? 40.0;
    Widget button = Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.surface,
        border: Border.all(color: c.line),
      ),
      child: Stack(
        children: [
          Center(
            child: IconTheme(
              data: IconThemeData(color: c.text, size: 20),
              child: icon,
            ),
          ),
          if (badge)
            Positioned(
              top: 8,
              right: 9,
              child: Container(
                key: const ValueKey('sw-bell-dot'),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: c.familyDot,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.surface, width: 2),
                ),
              ),
            ),
        ],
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
