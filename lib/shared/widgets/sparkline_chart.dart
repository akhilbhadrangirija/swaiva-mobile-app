import 'package:flutter/material.dart';

import '../../app/theme/swaiva_colors.dart';

/// Lightweight sparkline chart reproducing the exact SVG smooth curve math from the HTML reference.
class SparklineChart extends StatelessWidget {
  final List<double> values;
  final double width;
  final double height;
  final Color? lineColor;
  final Color? dotColor;
  final bool showDots;
  final bool showGradientFill;

  const SparklineChart({
    super.key,
    required this.values,
    this.width = 118,
    this.height = 44,
    this.lineColor,
    this.dotColor,
    this.showDots = true,
    this.showGradientFill = false,
  });

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) {
      return SizedBox(width: width, height: height);
    }
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SparklinePainter(
          values: values,
          lineColor: lineColor ?? context.sw.chartLine,
          dotColor: dotColor ?? context.sw.paper,
          fillColor: context.sw.chartFill,
          showDots: showDots,
          showGradientFill: showGradientFill,
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final Color lineColor;
  final Color dotColor;
  final Color fillColor;
  final bool showDots;
  final bool showGradientFill;

  _SparklinePainter({
    required this.values,
    required this.lineColor,
    required this.dotColor,
    required this.fillColor,
    required this.showDots,
    required this.showGradientFill,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) {
      if (values.isNotEmpty) {
        final p = Offset(size.width / 2, size.height / 2);
        canvas.drawCircle(
          p,
          4,
          Paint()
            ..color = dotColor
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          p,
          4,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      return;
    }

    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final range = (max - min) == 0 ? 1.0 : (max - min);

    final points = <Offset>[];
    for (int i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final y =
          size.height - 4 - ((values[i] - min) / range) * (size.height - 8);
      points.add(Offset(x, y));
    }

    final path = Path();
    path.moveTo(points[0].dx, points[0].dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = i > 0 ? points[i - 1] : points[i];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = (i + 2 < points.length) ? points[i + 2] : p2;

      final c1 = Offset(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
      );
      final c2 = Offset(
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
      );

      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }

    if (showGradientFill) {
      final fillPath = Path.from(path);
      fillPath.lineTo(points.last.dx, size.height);
      fillPath.lineTo(points.first.dx, size.height);
      fillPath.close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            fillColor,
            fillColor.withAlpha(0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawPath(fillPath, fillPaint);
    }

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    if (showDots) {
      for (int i = 0; i < points.length; i++) {
        final isLast = i == points.length - 1;
        final r = isLast ? 3.5 : 2.5;

        canvas.drawCircle(
          points[i],
          r,
          Paint()
            ..color = dotColor
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          points[i],
          r,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => true;
}
