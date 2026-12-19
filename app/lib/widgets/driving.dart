import 'package:flutter/material.dart';

import '../services/danger.dart';
import '../services/trip_controller.dart';
import '../theme.dart';
import 'pill_button.dart';

/// At the top of the map during a trip: all clear, or the nearest danger ahead.
class StatusCard extends StatelessWidget {
  const StatusCard({super.key, required this.danger, required this.connected});

  final DangerAhead? danger;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final (look, icon) = _lookOf(danger, connected: connected);
    final (title, detail) = describeRoad(danger, connected: connected);
    return Material(
      color: look.background,
      elevation: 4,
      shadowColor: floatingShadow,
      borderRadius: BorderRadius.circular(cardRadius),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: look.foreground, size: 34),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: look.foreground,
                      fontSize: 21,
                      letterSpacing: -0.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      style: TextStyle(
                        color: look.foreground,
                        fontFeatures: evenDigits,
                        fontSize: danger == null ? 16 : 24,
                        fontWeight: danger == null ? FontWeight.w500 : FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

(AlertLook, IconData) _lookOf(DangerAhead? danger, {required bool connected}) => switch (danger) {
  final danger? when danger.alert.isHeadsUp => (AlertLook.headsUp, Icons.info),
  final danger? when danger.isCrashZone => (AlertLook.crash, Icons.car_crash),
  _? => (AlertLook.caution, Icons.warning_rounded),
  null when !connected => (AlertLook.offline, Icons.cloud_off),
  null => (AlertLook.clear, Icons.check_circle),
};

/// The whole interface of the small floating window, which cannot be touched: one line that scales to fit.
class FloatingStatus extends StatelessWidget {
  const FloatingStatus({super.key, required this.danger, required this.connected, required this.speedKmh});

  final DangerAhead? danger;
  final bool connected;
  final double speedKmh;

  @override
  Widget build(BuildContext context) {
    final (look, icon) = _lookOf(danger, connected: connected);
    final (title, detail) = describeRoad(danger, connected: connected);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: double.infinity,
        color: look.background,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(icon, color: look.foreground, size: 20),
                  Text(
                    title,
                    style: TextStyle(color: look.foreground, fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              Text(
                danger == null ? '${speedKmh.round()} km/h' : detail!,
                style: TextStyle(
                  color: look.foreground,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  fontFeatures: evenDigits,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// At the bottom of the map during a trip: speed, and large buttons only.
class DrivingPanel extends StatelessWidget {
  const DrivingPanel({super.key, required this.trip, required this.onReport});

  final TripController trip;

  /// Called with `stopped` or `crash`.
  final ValueChanged<String> onReport;

  Future<void> _chooseReport(BuildContext context) async {
    final type = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: sheetShape),
      builder: (_) => const _ReportSheet(),
    );
    if (type != null) onReport(type);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: floatingShadow,
      borderRadius: sheetShape,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        children: [
                          Text(
                            '${trip.speedKmh.round()}',
                            style: const TextStyle(
                              color: MapColors.text,
                              fontSize: 64,
                              height: 1,
                              letterSpacing: -2,
                              fontFeatures: evenDigits,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Text('km/h', style: TextStyle(color: MapColors.textMuted, fontSize: 18)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      spacing: 10,
                      children: [
                        PillButton(
                          label: 'Report',
                          icon: Icons.campaign,
                          height: 56,
                          onPressed: () => _chooseReport(context),
                        ),
                        PillButton(label: 'End trip', danger: true, height: 56, onPressed: trip.endTrip),
                      ],
                    ),
                  ),
                ],
              ),
              if (trip.demoDrive) ...[
                const SizedBox(height: 12),
                Row(
                  spacing: 12,
                  children: [
                    for (final (label, action) in [
                      if (trip.demoBraking)
                        ('Drive on', trip.demoDriveOn)
                      else ...[
                        ('Brake hard', trip.demoBrake),
                        ('Crash', trip.demoCrash),
                      ],
                    ])
                      Expanded(
                        child: PillButton(
                          label: label,
                          danger: label == 'Crash',
                          height: 44,
                          onPressed: action,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportSheet extends StatelessWidget {
  const _ReportSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            const Text(
              'What did you see?',
              style: TextStyle(fontSize: 24, letterSpacing: -0.6, fontWeight: FontWeight.w700),
            ),
            for (final (label, icon, type) in const [
              ('Stopped vehicle', Icons.warning_rounded, 'stopped'),
              ('Accident', Icons.car_crash, 'crash'),
            ])
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(type),
                icon: Icon(icon, size: 32),
                label: Text(label),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(84),
                  backgroundColor: AlertLook.caution.background,
                  foregroundColor: AlertLook.caution.foreground,
                  textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 24, fontWeight: FontWeight.w700),
                ),
              ),
            const Text(
              'Cars behind you will be warned.',
              style: TextStyle(fontSize: 16, color: MapColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
