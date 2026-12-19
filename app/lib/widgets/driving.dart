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
    final (look, icon, title, detail) = switch (danger) {
      final danger? when danger.alert.isHeadsUp => (
        AlertLook.headsUp,
        Icons.info_outline,
        '${danger.hazard.name} on your route',
        'About ${formatDistance(danger.distanceM)} ahead',
      ),
      final danger? => (
        danger.isCrashZone ? AlertLook.crash : AlertLook.caution,
        danger.isCrashZone ? Icons.car_crash : Icons.warning_rounded,
        '${danger.hazard.name} ahead',
        formatDistance(danger.distanceM),
      ),
      null when !connected => (
        AlertLook.offline,
        Icons.cloud_off,
        'No connection',
        'You will not get warnings until it is back',
      ),
      null => (AlertLook.clear, Icons.check_circle_outline, 'All clear', null),
    };
    return Material(
      color: look.background,
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: look.foreground, size: 36),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: look.foreground, fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      style: TextStyle(
                        color: look.foreground,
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
      builder: (_) => const _ReportSheet(),
    );
    if (type != null) onReport(type);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: Colors.black54,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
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
                              fontFamily: headingFont,
                              color: MapColors.text,
                              fontSize: 52,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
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
                          icon: Icons.campaign_outlined,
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
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            const Text('What did you see?', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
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
