import 'package:flutter/material.dart';

import '../models/hazard.dart';
import '../theme.dart';

/// Marks a hazard on the map with a pulsing ring: red for a confirmed crash, yellow "!" otherwise.
class HazardMarker extends StatefulWidget {
  const HazardMarker({super.key, required this.hazard});

  static const size = 96.0;

  final Hazard hazard;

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
    final look = widget.hazard.isConfirmedCrash ? AlertLook.crash : AlertLook.caution;
    return Stack(
      alignment: Alignment.center,
      children: [
        FadeTransition(
          opacity: Tween(begin: 0.6, end: 0.0).animate(_pulse),
          child: ScaleTransition(
            scale: Tween(begin: 0.4, end: 1.0).animate(_pulse),
            child: DecoratedBox(
              decoration: BoxDecoration(color: look.background, shape: BoxShape.circle),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: look.background,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: Icon(
            widget.hazard.isConfirmedCrash ? Icons.car_crash : Icons.priority_high,
            color: look.foreground,
            size: 24,
            semanticLabel: widget.hazard.name,
          ),
        ),
      ],
    );
  }
}
