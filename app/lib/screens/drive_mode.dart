import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/hazard_alert.dart';
import '../services/alert_controller.dart';
import '../services/trip_controller.dart';
import '../theme.dart';

/// The screen during a trip: big, simple and readable at a glance.
class DriveModeScreen extends StatelessWidget {
  const DriveModeScreen({super.key, required this.trip, required this.alerts, required this.onShowMap});

  final TripController trip;
  final AlertController alerts;
  final VoidCallback onShowMap;

  static const _visibilityNames = {
    'clear': 'Clear',
    'moderate': 'Light fog',
    'dense': 'Dense fog',
    'very_dense': 'Very dense fog',
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([trip, alerts]),
      builder: (context, _) => _buildScreen(),
    );
  }

  Widget _buildScreen() {
    final speed = trip.position?.speed ?? 0;
    final speedKmh = speed.isFinite && speed > 0 ? (speed * 3.6).round() : 0;
    final danger = nearestDangerAhead(trip, alerts);
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      Text(
                        '$speedKmh',
                        style: const TextStyle(
                          fontFamily: headingFont,
                          color: Colors.white,
                          fontSize: 140,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                      const Text('km/h', style: TextStyle(color: AppColors.ice, fontSize: 28)),
                      const SizedBox(height: 24),
                      Text(
                        _visibilityNames[alerts.visibility] ?? 'Visibility unknown',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _StatusCard(danger: danger, connected: trip.connected),
              const SizedBox(height: 20),
              Row(
                spacing: 16,
                children: [
                  Expanded(
                    child: _BigButton(label: 'Map', onPressed: onShowMap, filled: false),
                  ),
                  Expanded(
                    child: _BigButton(label: 'End trip', onPressed: trip.endTrip, filled: true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A hazard the driver was warned about, and how far ahead it is now.
typedef DangerAhead = ({HazardAlert alert, double distanceM});

/// The closest hazard the driver was warned about that is still ahead, if any.
DangerAhead? nearestDangerAhead(TripController trip, AlertController alerts) {
  final position = trip.position;
  if (position == null) return null;
  final car = LatLng(position.latitude, position.longitude);
  const distance = Distance();
  DangerAhead? nearest;
  for (final alert in alerts.warnings.values) {
    final hazard = alerts.hazards[alert.hazardId];
    if (hazard == null) continue;
    final distanceM = distance.as(LengthUnit.Meter, car, hazard.position);
    final offset = (distance.bearing(car, hazard.position) - trip.heading + 540) % 360 - 180;
    if (offset.abs() > AppConfig.aheadAngleDeg || distanceM > AppConfig.dangerShownWithinM) continue;
    if (nearest == null || distanceM < nearest.distanceM) nearest = (alert: alert, distanceM: distanceM);
  }
  return nearest;
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.danger, required this.connected});

  final DangerAhead? danger;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, title, detail) = switch (danger) {
      final danger? => (
        danger.alert.isUrgent ? const Color(0xFFC40000) : const Color(0xFFF2B705),
        danger.alert.isUrgent ? Colors.white : Colors.black,
        danger.alert.type == 'crash' ? 'Accident ahead' : 'Vehicle stopped ahead',
        '${_formatDistance(danger.distanceM)} · Slow down',
      ),
      null when !connected => (AppColors.slate, Colors.white, 'No connection', 'Warnings will resume'),
      null => (const Color(0xFF14803A), Colors.white, 'All clear', 'No warnings ahead'),
    };
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: headingFont,
                color: foreground,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(color: foreground, fontSize: 24, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDistance(double metres) =>
      metres >= 1000 ? '${(metres / 1000).toStringAsFixed(1)} km' : '${(metres / 10).round() * 10} m';
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onPressed, required this.filled});

  final String label;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(84),
      backgroundColor: filled ? AppColors.ice : Colors.white.withValues(alpha: 0.12),
      foregroundColor: filled ? AppColors.navy : Colors.white,
      textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 26, fontWeight: FontWeight.w700),
    );
    return FilledButton(onPressed: onPressed, style: style, child: Text(label));
  }
}
