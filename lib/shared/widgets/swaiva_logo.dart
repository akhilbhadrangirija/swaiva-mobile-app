import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/swaiva_colors.dart';

/// Vector Swaiva atomic/orbital logo (3 intersecting ellipses rotated by 60 degrees)
/// matching the SVG `<symbol id="logo">` from the HTML reference.
class SwaivaLogo extends StatelessWidget {
  final double size;
  final Color? color;
  final double strokeWidth;

  const SwaivaLogo({
    super.key,
    this.size = 32,
    this.color,
    this.strokeWidth = 1.35,
  });

  @override
  Widget build(BuildContext context) {
    final logoColor = color ?? context.sw.primary;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SwaivaLogoPainter(
          color: logoColor,
          strokeWidth: strokeWidth * (size / 40.0),
        ),
      ),
    );
  }
}

class _SwaivaLogoPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  _SwaivaLogoPainter({required this.color, required this.strokeWidth});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final rx = (8.4 / 40.0) * size.width;
    final ry = (16.5 / 40.0) * size.height;

    // Draw 3 ellipses rotated at 0, 60, and 120 degrees
    for (int i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(i * math.pi / 3); // 60 degrees in radians
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SwaivaLogoPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}
