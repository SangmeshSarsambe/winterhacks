import 'package:flutter/material.dart';

import '../config.dart';
import '../models/hazard_alert.dart';
import '../services/alert_controller.dart';
import '../theme.dart';

/// Shows alerts as a large banner at the top of every screen, leaving the map visible.
class AlertOverlay extends StatelessWidget {
  const AlertOverlay({super.key, required this.alerts, required this.child});

  final AlertController alerts;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Align(
          alignment: Alignment.topCenter,
          child: ListenableBuilder(
            listenable: alerts,
            builder: (context, _) => AnimatedSwitcher(
              duration: AppConfig.bannerSlideDuration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (banner, animation) => SlideTransition(
                position: Tween(begin: const Offset(0, -1), end: Offset.zero).animate(animation),
                child: banner,
              ),
              child: switch (alerts.current) {
                final alert? => _AlertBanner(alert, key: ValueKey((alert.hazardId, alert.level))),
                null => const SizedBox.shrink(),
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner(this.alert, {super.key});

  final HazardAlert alert;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (alert.level) {
      'urgent' => (const Color(0xFFC40000), Colors.white),
      'reminder' => (const Color(0xFFF2B705), Colors.black),
      _ => (AppColors.blue, Colors.white),
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Material(
            color: background,
            elevation: 8,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(Icons.warning_rounded, color: foreground, size: 64),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      alert.message,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 30,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
