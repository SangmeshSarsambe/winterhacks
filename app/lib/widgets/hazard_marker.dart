import 'package:flutter/material.dart';

/// A warning sign with a pulsing ring, marking a crash on the map.
class HazardMarker extends StatefulWidget {
  const HazardMarker({super.key});

  static const size = 96.0;

  @override
  State<HazardMarker> createState() => _HazardMarkerState();
}

class _HazardMarkerState extends State<HazardMarker> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFC40000);
    return Stack(
      alignment: Alignment.center,
      children: [
        FadeTransition(
          opacity: Tween(begin: 0.6, end: 0.0).animate(_pulse),
          child: ScaleTransition(
            scale: Tween(begin: 0.4, end: 1.0).animate(_pulse),
            child: const DecoratedBox(
              decoration: BoxDecoration(color: red, shape: BoxShape.circle),
              child: SizedBox.expand(),
            ),
          ),
        ),
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: red,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: const Icon(Icons.car_crash, color: Colors.white, size: 22, semanticLabel: 'Accident'),
        ),
      ],
    );
  }
}
