import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// The car on the map: a blue dot with a white ring, and a cone showing the direction of travel.
class CarDot extends StatelessWidget {
  const CarDot({super.key, this.heading});

  static const size = 80.0;

  /// Degrees clockwise from north, or null when not moving.
  final double? heading;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(size), painter: _CarDotPainter(heading));
}

class _CarDotPainter extends CustomPainter {
  _CarDotPainter(this.heading);

  final double? heading;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    if (heading case final degrees?) {
      final direction = (degrees - 90) * pi / 180;
      const spread = 28 * pi / 180;
      final reach = size.width / 2;
      canvas.drawPath(
        Path()
          ..moveTo(centre.dx, centre.dy)
          ..arcTo(Rect.fromCircle(center: centre, radius: reach), direction - spread, spread * 2, false)
          ..close(),
        Paint()
          ..shader = RadialGradient(
            colors: [MapColors.blue.withValues(alpha: 0.7), MapColors.blue.withValues(alpha: 0.05)],
          ).createShader(Rect.fromCircle(center: centre, radius: reach)),
      );
    }
    canvas.drawCircle(centre, 17, Paint()..color = MapColors.blue.withValues(alpha: 0.15));
    canvas.drawCircle(
      centre.translate(0, 1),
      11,
      Paint()
        ..color = Colors.black26
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawCircle(centre, 11, Paint()..color = Colors.white);
    canvas.drawCircle(centre, 8, Paint()..color = MapColors.blue);
  }

  @override
  bool shouldRepaint(_CarDotPainter old) => old.heading != heading;
}
