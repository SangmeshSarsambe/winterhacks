import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../theme.dart';

/// Shows where north is once the map is turned. Pressing it puts north back up.
class Compass extends StatelessWidget {
  const Compass({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final degrees = MapCamera.of(context).rotation % 360;
    if (min(degrees, 360 - degrees) < 1) return const SizedBox.shrink();
    return SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.only(top: 124, right: 12),
          child: Material(
            color: Colors.white,
            elevation: 3,
            shadowColor: floatingShadow,
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: 'Turn north up',
              onPressed: onPressed,
              icon: Transform.rotate(
                angle: degrees * pi / 180,
                child: const CustomPaint(size: Size(12, 28), painter: _NeedlePainter()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A compass needle: red points north.
class _NeedlePainter extends CustomPainter {
  const _NeedlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    for (final (tip, colour) in [(0.0, MapColors.danger), (size.height, MapColors.line)]) {
      canvas.drawPath(
        Path()
          ..moveTo(size.width / 2, tip)
          ..lineTo(size.width, middle)
          ..lineTo(0, middle)
          ..close(),
        Paint()..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(_NeedlePainter old) => false;
}
