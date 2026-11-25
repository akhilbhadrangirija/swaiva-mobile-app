import 'package:flutter/material.dart';

import '../../app/theme/swaiva_colors.dart';

/// `.paper`: the light card used for the health story, trends and the
/// timeline preview. 18 padding, radius 26 (28 on light). Text inside uses
/// `c.paperStrong` / `c.paperBody` / `c.paperMuted`.
class PaperCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? borderRadius;
  final VoidCallback? onTap;

  const PaperCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = const EdgeInsets.only(top: 10),
    this.borderRadius,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final radius = BorderRadius.circular(borderRadius ?? c.radiusCard);
    Widget card = Container(
      padding: padding,
      decoration: BoxDecoration(color: c.paper, borderRadius: radius),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: c.paperStrong),
        child: child,
      ),
    );
    if (onTap != null) {
      card = Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(borderRadius: radius, onTap: onTap, child: card),
      );
    }
    return Padding(padding: margin ?? EdgeInsets.zero, child: card);
  }
}
