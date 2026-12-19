import 'package:flutter/material.dart';

import '../config.dart';
import '../services/alert_controller.dart';
import '../services/danger.dart';
import '../services/trip_controller.dart';
import '../theme.dart';

/// Shows alerts as a pop-up over the lower part of the screen, so the map stays visible above it.
class AlertOverlay extends StatelessWidget {
  const AlertOverlay({super.key, required this.alerts, required this.trip, required this.child});

  final AlertController alerts;
  final TripController trip;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Align(
          alignment: Alignment.bottomCenter,
          child: ListenableBuilder(
            listenable: Listenable.merge([alerts, trip]),
            builder: (context, _) => AnimatedSwitcher(
              duration: AppConfig.popupSlideDuration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.bottomCenter, children: [...previous, ?current]),
              transitionBuilder: (popup, animation) => SlideTransition(
                position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(animation),
                child: popup,
              ),
              child: switch (popupDanger(trip, alerts)) {
                final danger? => _AlertPopup(
                  key: ValueKey(danger.hazard.hazardId),
                  danger: danger,
                  onClose: alerts.dismiss,
                ),
                null => const SizedBox.shrink(),
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _AlertPopup extends StatelessWidget {
  const _AlertPopup({super.key, required this.danger, required this.onClose});

  final DangerAhead danger;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final look = danger.isCrashZone ? AlertLook.crash : AlertLook.caution;
    final advice = danger.alert.isUrgent ? 'Slow down' : 'Get ready to slow down';
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 600,
        maxHeight: MediaQuery.sizeOf(context).height * AppConfig.popupMaxHeight,
      ),
      child: Material(
        color: look.background,
        elevation: 16,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              danger.isCrashZone ? Icons.car_crash : Icons.warning_rounded,
                              color: look.foreground,
                              size: 44,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              danger.title,
                              style: TextStyle(
                                color: look.foreground,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          formatDistance(danger.distanceM),
                          style: TextStyle(
                            fontFamily: headingFont,
                            color: look.foreground,
                            fontSize: 64,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          advice,
                          style: TextStyle(color: look.foreground, fontSize: 32, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: onClose,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                    backgroundColor: look.foreground,
                    foregroundColor: look == AlertLook.crash ? look.background : Colors.white,
                    textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Got it'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
