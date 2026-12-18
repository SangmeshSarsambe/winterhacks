import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/route_weather.dart';
import '../services/alert_controller.dart';
import '../services/emergency_settings.dart';
import '../services/route_planner.dart';
import '../services/trip_controller.dart';
import '../theme.dart';
import '../widgets/car_dot.dart';
import '../widgets/hazard_marker.dart';
import 'drive_mode.dart';
import 'place_search.dart';
import 'settings.dart';

class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({
    super.key,
    required this.trip,
    required this.planner,
    required this.alerts,
    this.settings,
  });

  final TripController trip;
  final RoutePlanner planner;
  final AlertController alerts;

  /// Emergency contacts, edited from the app bar. Optional in tests.
  final EmergencySettings? settings;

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
    widget.planner.addListener(_onPlannerChanged);
    _onTripChanged();
  }

  @override
  void dispose() {
    widget.trip.removeListener(_onTripChanged);
    widget.planner.removeListener(_onPlannerChanged);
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
      widget.planner.cancel();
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

  /// Shows the whole route once it is found.
  void _onPlannerChanged() {
    final route = widget.planner.route;
    if (route != null && _mapReady && !widget.trip.tripActive) {
      _following = false;
      _mapController.fitCamera(
        CameraFit.coordinates(coordinates: route.points, padding: const EdgeInsets.all(48)),
      );
    }
    setState(() {});
  }

  void _onMapTap(LatLng point) {
    final car = _carPosition.value;
    if (!widget.planner.planning || widget.trip.tripActive || car == null) return;
    widget.planner.routeTo(widget.planner.start?.position ?? car, point).then((_) => _showRoute());
  }

  /// Searches for where to go, then plans the route there.
  Future<void> _openSearch() async {
    final planner = widget.planner;
    final result = await Navigator.of(context).push<PlaceSearchResult>(
      MaterialPageRoute(
        builder: (_) => PlaceSearchScreen(api: planner.api, near: _carPosition.value, from: planner.start),
      ),
    );
    if (result == null || !mounted) return;
    planner
      ..cancel()
      ..begin(start: result.from);
    final start = result.from?.position ?? _carPosition.value;
    if (result.to case final to? when start != null) {
      await planner.routeTo(start, to.position, destinationName: to.name);
      _showRoute();
    }
  }

  /// A searched place may be far off screen, so fit the whole route in view.
  void _showRoute() {
    final route = widget.planner.route;
    if (route == null || !_mapReady || !mounted) return;
    _following = false;
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: route.points,
        padding: const EdgeInsets.fromLTRB(48, 200, 48, 48), // clear of the search bar, with room for the pin
        maxZoom: AppConfig.mapZoom,
      ),
    );
  }

  Future<void> _startTrip() async {
    final trip = widget.trip;
    final planned = widget.planner.route != null;
    final routeId = await widget.planner.saveTrip(trip.vehicleId);
    await trip.startTrip(routeId: routeId);
    if (planned && routeId == null) {
      trip.showNotice('Could not save your route. You will still be warned about crashes nearby.');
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
    final planner = widget.planner;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned.fill(
            child: switch ((trip.error, position)) {
              (final error?, _) => _LocationError(message: error, onRetry: trip.watchPosition),
              (_, final position?) => _buildMap(position),
              _ => const Center(child: Text('Finding your location…')),
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SearchBar(
                    planning: planner.planning && !trip.tripActive,
                    onRoute: trip.tripActive && trip.routeId != null,
                    destination: switch ((planner.destinationName, planner.destination)) {
                      (final name?, _) => name,
                      (null, _?) => 'Dropped pin',
                      _ => null,
                    },
                    enabled: showMap && !trip.tripActive,
                    onTap: _openSearch,
                    onClose: planner.cancel,
                    onSettings: switch (widget.settings) {
                      final settings? => () => Navigator.of(
                        context,
                      ).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(settings: settings))),
                      null => null,
                    },
                  ),
                  const SizedBox(height: 10),
                  _StatusChip(trip: trip),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: showMap
          ? FloatingActionButton.small(
              tooltip: 'Centre on my position',
              elevation: 3,
              shape: const CircleBorder(),
              onPressed: () => _centreOnCar(position),
              child: const Icon(Icons.my_location),
            )
          : null,
      bottomNavigationBar: _TripSheet(
        trip: trip,
        planner: planner,
        alerts: widget.alerts,
        canStart: showMap,
        onStartTrip: _startTrip,
        onShowDriveMode: () => setState(() => _driveMode = true),
        onSearch: _openSearch,
      ),
    );
  }

  Widget _buildMap(LatLng position) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: position,
        initialZoom: AppConfig.mapZoom,
        // North stays up, so the direction cone on the car stays true.
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onMapReady: _onMapReady,
        onTap: (_, point) => _onMapTap(point),
        onPositionChanged: (_, hasGesture) {
          if (hasGesture) _following = false;
        },
      ),
      children: [
        TileLayer(urlTemplate: AppConfig.tileUrl, userAgentPackageName: AppConfig.userAgent),
        if (widget.planner.route case final route?)
          PolylineLayer(
            polylines: [
              Polyline(
                points: route.points,
                strokeWidth: 6,
                color: MapColors.route,
                borderStrokeWidth: 2,
                borderColor: MapColors.routeEdge,
              ),
            ],
          ),
        if ((widget.planner.start, widget.planner.route) case (final start?, _?))
          CircleLayer(
            circles: [
              CircleMarker(
                point: start.position,
                radius: 7,
                color: Colors.white,
                borderColor: MapColors.routeEdge,
                borderStrokeWidth: 3,
              ),
            ],
          ),
        if (widget.planner.destination case final destination?)
          MarkerLayer(
            markers: [
              Marker(
                point: destination,
                width: 48,
                height: 48,
                alignment: Alignment.topCenter,
                child: const Icon(Icons.location_on, size: 48, color: MapColors.pin),
              ),
            ],
          ),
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
          builder: (context, car, _) => MarkerLayer(
            markers: [
              Marker(
                point: car ?? position,
                width: CarDot.size,
                height: CarDot.size,
                child: CarDot(heading: widget.trip.isMoving ? widget.trip.heading : null),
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

/// The floating search pill at the top. Destinations are chosen on the map.
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.planning,
    required this.onRoute,
    required this.destination,
    required this.enabled,
    required this.onTap,
    required this.onClose,
    required this.onSettings,
  });

  final bool planning;
  final bool onRoute;
  final String? destination;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Colors.black45,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: enabled ? onTap : null,
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              const SizedBox(width: 16),
              const Icon(Icons.shield_outlined, color: MapColors.blue),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  switch ((planning, onRoute)) {
                    (true, _) => destination ?? 'Tap the map to set your destination',
                    (_, true) => 'Following your route',
                    _ => 'Where to?',
                  },
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    color: planning || onRoute ? MapColors.text : MapColors.textMuted,
                  ),
                ),
              ),
              if (planning)
                IconButton(tooltip: 'Cancel route', onPressed: onClose, icon: const Icon(Icons.close))
              else if (onSettings != null)
                IconButton(
                  tooltip: 'Emergency contacts',
                  onPressed: onSettings,
                  icon: const Icon(Icons.contact_emergency_outlined, color: MapColors.textMuted),
                ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.trip});

  final TripController trip;

  @override
  Widget build(BuildContext context) {
    final text =
        trip.notice ??
        switch ((trip.connected, trip.tripActive)) {
          (false, _) => 'Connecting to the server…',
          (true, true) => 'Trip active',
          (true, false) => 'Live',
        };
    return Material(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 10, color: trip.connected ? MapColors.green : MapColors.textMuted),
            const SizedBox(width: 8),
            Flexible(
              child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The white sheet at the bottom, like a maps app: route details and the main actions.
class _TripSheet extends StatelessWidget {
  const _TripSheet({
    required this.trip,
    required this.planner,
    required this.alerts,
    required this.canStart,
    required this.onStartTrip,
    required this.onShowDriveMode,
    required this.onSearch,
  });

  final TripController trip;
  final RoutePlanner planner;
  final AlertController alerts;
  final bool canStart;
  final VoidCallback onStartTrip;
  final VoidCallback onShowDriveMode;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final planning = planner.planning && !trip.tripActive;
    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: Colors.black54,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: MapColors.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 12),
              if (planning) _RouteSummary(planner: planner, alerts: alerts),
              if (trip.tripActive)
                const Text(
                  'You will be warned about crashes ahead.',
                  style: TextStyle(fontSize: 16, color: MapColors.textMuted),
                ),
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
                        child: _PillButton(label: label, danger: label == 'Crash', onPressed: action),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Row(
                spacing: 12,
                children: [
                  if (trip.tripActive) ...[
                    Expanded(
                      child: _PillButton(label: 'Drive mode', icon: Icons.speed, onPressed: onShowDriveMode),
                    ),
                    Expanded(
                      child: _PillButton(label: 'End trip', danger: true, onPressed: trip.endTrip),
                    ),
                  ] else ...[
                    Expanded(
                      child: planning
                          ? _PillButton(label: 'Cancel', onPressed: planner.cancel)
                          : _PillButton(
                              label: 'Directions',
                              icon: Icons.directions,
                              onPressed: canStart ? onSearch : null,
                            ),
                    ),
                    Expanded(
                      child: _PillButton(
                        label: planning ? 'Start' : 'Start trip',
                        icon: Icons.navigation,
                        filled: true,
                        onPressed: canStart && (!planning || planner.route != null) ? onStartTrip : null,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.filled = false,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    const size = Size.fromHeight(52);
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
    if (filled) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(backgroundColor: MapColors.blue, shape: shape, minimumSize: size),
        child: child,
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: size,
        foregroundColor: danger ? MapColors.danger : MapColors.blue,
        side: const BorderSide(color: MapColors.line),
      ),
      child: child,
    );
  }
}

/// Route time in large type, then distance and crashes, as a maps app shows them.
class _RouteSummary extends StatelessWidget {
  const _RouteSummary({required this.planner, required this.alerts});

  final RoutePlanner planner;
  final AlertController alerts;

  @override
  Widget build(BuildContext context) {
    final route = planner.route;
    if (route == null) {
      // Until a destination is chosen, the search bar says what to do.
      final text = planner.loading ? 'Finding a route…' : planner.error;
      if (text == null) return const SizedBox.shrink();
      return Text(text, style: const TextStyle(fontSize: 17, color: MapColors.textMuted));
    }
    final crashes = hazardsOnRoute(route.points, alerts.hazards.values).length;
    final minutes = (route.durationS / 60).round();
    final time = minutes >= 60 ? '${minutes ~/ 60} h ${minutes % 60} min' : '$minutes min';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (planner.start case final start?)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'From ${start.name}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, color: MapColors.textMuted),
            ),
          ),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: time,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: MapColors.green),
              ),
              TextSpan(
                text: '  (${(route.distanceM / 1000).toStringAsFixed(1)} km)',
                style: const TextStyle(fontSize: 18, color: MapColors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          switch (crashes) {
            0 => 'No crashes reported on this route',
            1 => '1 crash reported on this route',
            _ => '$crashes crashes reported on this route',
          },
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: crashes == 0 ? MapColors.textMuted : MapColors.danger,
          ),
        ),
        if (route.weather?.summarize() case final weather?) ...[
          const SizedBox(height: 8),
          _WeatherLine(weather: weather),
        ],
      ],
    );
  }
}

class _WeatherLine extends StatelessWidget {
  const _WeatherLine({required this.weather});

  final WeatherSummary weather;

  @override
  Widget build(BuildContext context) {
    final colour = weather.warning ? MapColors.warning : MapColors.textMuted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          switch (weather.condition) {
            WeatherCondition.clear => Icons.wb_sunny_outlined,
            WeatherCondition.cloudy => Icons.cloud_outlined,
            WeatherCondition.fog => Icons.foggy,
            WeatherCondition.rain => Icons.umbrella_outlined,
            WeatherCondition.snow => Icons.ac_unit,
            WeatherCondition.storm => Icons.thunderstorm_outlined,
          },
          size: 20,
          color: colour,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                weather.text,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: colour),
              ),
              // Open-Meteo data is CC BY 4.0, which asks for credit where it is shown.
              const Text(
                'Weather by Open-Meteo.com',
                style: TextStyle(fontSize: 12, color: MapColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
