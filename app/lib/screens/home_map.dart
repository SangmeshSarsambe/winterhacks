import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../services/alert_controller.dart';
import '../services/trip_controller.dart';
import '../theme.dart';
import '../widgets/hazard_marker.dart';
import 'drive_mode.dart';

class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({super.key, required this.trip, required this.alerts});

  final TripController trip;
  final AlertController alerts;

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen> with SingleTickerProviderStateMixin {
  final _mapController = MapController();
  bool _mapReady = false;

  /// Drive mode opens when a trip starts. The driver can switch to the map and back.
  bool _driveMode = false;

  /// Off once the driver drags the map, until they press the centre button.
  bool _following = true;

  // Positions arrive about once a second. The car slides from one to the next.
  late final Ticker _ticker = createTicker(_onFrame);
  final _carPosition = ValueNotifier<LatLng?>(null);
  LatLng? _slideFrom;
  LatLng? _slideTo;
  Duration _slideStart = Duration.zero;
  Duration _now = Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.trip.addListener(_onTripChanged);
    _onTripChanged();
  }

  @override
  void dispose() {
    widget.trip.removeListener(_onTripChanged);
    _ticker.dispose();
    _carPosition.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _onTripChanged() {
    final trip = widget.trip;
    if (trip.tripActive && !_ticker.isActive) {
      _driveMode = true;
      _following = true;
      _now = _slideStart = Duration.zero;
      _ticker.start();
    } else if (!trip.tripActive && _ticker.isActive) {
      _driveMode = false;
      _ticker.stop();
      _carPosition.value = _slideTo;
    }

    final next = switch (trip.position) {
      final position? => LatLng(position.latitude, position.longitude),
      null => null,
    };
    if (next == _slideTo) return;
    final shown = _carPosition.value;
    final isNear =
        shown != null && next != null && const Distance().distance(shown, next) < AppConfig.maxSlideM;
    final canSlide = _ticker.isActive && isNear;
    _slideFrom = canSlide ? shown : next;
    _slideTo = next;
    _slideStart = _now;
    if (!canSlide) _carPosition.value = next;

    // Somewhere else entirely, such as after switching demo drive: show it at once.
    if (next != null && !isNear && _mapReady) {
      _following = true;
      _mapController.move(next, AppConfig.mapZoom);
    }
  }

  void _onFrame(Duration elapsed) {
    _now = elapsed;
    final from = _slideFrom;
    final to = _slideTo;
    if (from == null || to == null) return;
    final progress = (elapsed - _slideStart).inMicroseconds / AppConfig.locationSendInterval.inMicroseconds;
    final car = _between(from, to, progress.clamp(0, 1));
    _carPosition.value = car;
    if (_following && _mapReady) _moveCameraTowards(car);
  }

  /// Follows the car, zooming out to include the crash while an alert shows.
  void _moveCameraTowards(LatLng car) {
    final camera = _mapController.camera;
    var center = car;
    var zoom = AppConfig.mapZoom;
    if (widget.alerts.currentHazard case final hazard?) {
      final fitted = CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([car, hazard.position]),
        padding: const EdgeInsets.fromLTRB(60, 140, 60, 60), // clear of the alert banner
        maxZoom: AppConfig.mapZoom,
      ).fit(camera);
      center = fitted.center;
      zoom = fitted.zoom;
    }
    _mapController.move(
      _between(camera.center, center, AppConfig.cameraEasing),
      lerpDouble(camera.zoom, zoom, AppConfig.cameraEasing)!,
    );
  }

  /// A reopened map keeps its old view, so always start at the car.
  void _onMapReady() {
    _mapReady = true;
    if (_carPosition.value case final car?) _mapController.move(car, AppConfig.mapZoom);
  }

  static LatLng _between(LatLng a, LatLng b, double t) =>
      LatLng(lerpDouble(a.latitude, b.latitude, t)!, lerpDouble(a.longitude, b.longitude, t)!);

  void _centreOnCar(LatLng position) {
    _following = true;
    if (!_ticker.isActive) _mapController.move(position, AppConfig.mapZoom);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: widget.trip, builder: (context, _) => _buildScreen(widget.trip));
  }

  Widget _buildScreen(TripController trip) {
    final position = switch (trip.position) {
      final current? => LatLng(current.latitude, current.longitude),
      null => null,
    };
    final showMap = position != null && trip.error == null;
    if (!showMap || _driveMode) _mapReady = false;
    if (_driveMode && trip.tripActive) {
      return DriveModeScreen(
        trip: trip,
        alerts: widget.alerts,
        onShowMap: () => setState(() => _driveMode = false),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dhundh Kavach'),
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.ice, AppColors.iceLight],
            ),
          ),
          child: SizedBox.expand(),
        ),
      ),
      body: switch ((trip.error, position)) {
        (final error?, _) => _LocationError(message: error, onRetry: trip.watchPosition),
        (_, final position?) => _buildMap(position),
        _ => const Center(child: Text('Finding your location…')),
      },
      floatingActionButton: showMap
          ? FloatingActionButton(
              tooltip: 'Centre on my position',
              onPressed: () => _centreOnCar(position),
              child: const Icon(Icons.my_location),
            )
          : null,
      bottomNavigationBar: _TripPanel(
        trip: trip,
        canStart: showMap,
        onShowDriveMode: () => setState(() => _driveMode = true),
      ),
    );
  }

  Widget _buildMap(LatLng position) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: position,
        initialZoom: AppConfig.mapZoom,
        onMapReady: _onMapReady,
        onPositionChanged: (_, hasGesture) {
          if (hasGesture) _following = false;
        },
      ),
      children: [
        TileLayer(urlTemplate: AppConfig.tileUrl, userAgentPackageName: AppConfig.userAgent),
        ListenableBuilder(
          listenable: widget.alerts,
          builder: (context, _) => MarkerLayer(
            markers: [
              for (final hazard in widget.alerts.hazards.values)
                Marker(
                  key: ValueKey(hazard.hazardId),
                  point: hazard.position,
                  width: HazardMarker.size,
                  height: HazardMarker.size,
                  child: const HazardMarker(),
                ),
            ],
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _carPosition,
          builder: (context, car, _) => CircleLayer(
            circles: [
              CircleMarker(
                point: car ?? position,
                radius: 10,
                color: Colors.blue,
                borderColor: Colors.white,
                borderStrokeWidth: 3,
              ),
            ],
          ),
        ),
        SimpleAttributionLayer.singleLink(
          text: '© OpenStreetMap contributors',
          alignment: Alignment.bottomLeft,
        ),
      ],
    );
  }
}

class _LocationError extends StatelessWidget {
  const _LocationError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _TripPanel extends StatelessWidget {
  const _TripPanel({required this.trip, required this.canStart, required this.onShowDriveMode});

  final TripController trip;
  final bool canStart;
  final VoidCallback onShowDriveMode;

  @override
  Widget build(BuildContext context) {
    final status =
        trip.notice ??
        switch ((trip.connected, trip.tripActive)) {
          (false, _) => 'Connecting to the server…',
          (true, true) => 'Trip active. You will be warned about crashes ahead.',
          (true, false) => 'Connected. Start a trip to get warnings.',
        };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 10,
              children: [
                Icon(
                  Icons.circle,
                  size: 12,
                  color: trip.connected ? const Color(0xFF14803A) : AppColors.slate,
                ),
                Expanded(
                  child: Text(status, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Demo drive'),
              subtitle: const Text('Pretend to drive on the demo road'),
              value: trip.demoDrive,
              onChanged: trip.tripActive ? null : trip.setDemoDrive,
            ),
            if (trip.demoDrive && trip.tripActive) ...[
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
                      child: OutlinedButton(
                        onPressed: action,
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                        child: Text(label),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (trip.tripActive) ...[
              OutlinedButton(
                onPressed: onShowDriveMode,
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                child: const Text('Drive mode'),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: trip.tripActive ? trip.endTrip : (canStart ? trip.startTrip : null),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              child: Text(trip.tripActive ? 'End trip' : 'Start trip'),
            ),
          ],
        ),
      ),
    );
  }
}
