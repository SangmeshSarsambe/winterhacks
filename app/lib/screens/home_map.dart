import 'dart:math' show max;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/route_weather.dart';
import '../services/alert_controller.dart';
import '../services/danger.dart';
import '../services/emergency_settings.dart';
import '../services/route_planner.dart';
import '../services/trip_controller.dart';
import '../theme.dart';
import '../widgets/car_dot.dart';
import '../widgets/driving.dart';
import '../widgets/hazard_marker.dart';
import '../widgets/pill_button.dart';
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
      _following = true;
      _now = _slideStart = Duration.zero;
      _ticker.start();
    } else if (!trip.tripActive && _ticker.isActive) {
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

  /// Reports what the driver saw, where they are now. [type] is `stopped` or `crash`.
  Future<void> _report(String type) async {
    final trip = widget.trip;
    final at = trip.position;
    final api = widget.alerts.hazardApi;
    if (at == null || api == null) return;
    try {
      await api.report(
        vehicleId: trip.vehicleId,
        type: type,
        at: LatLng(at.latitude, at.longitude),
        heading: trip.heading,
      );
      trip.showNotice('Reported. Cars behind you are being warned.');
    } catch (problem) {
      debugPrint('Report failed: $problem');
      trip.showNotice('Could not send the report. Check your connection.');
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
      // The pop-up covers the lower part of the screen, including some of the map.
      final screenHeight = MediaQuery.sizeOf(context).height;
      final covered = screenHeight * AppConfig.popupMaxHeight - (screenHeight - camera.nonRotatedSize.height);
      final fitted = CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([car, hazard.position]),
        padding: EdgeInsets.fromLTRB(60, 80, 60, 40 + max(0, covered)),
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
    setState(() => _following = true);
    if (!_ticker.isActive) _mapController.move(position, AppConfig.mapZoom);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.trip, widget.alerts]),
      builder: (context, _) => _buildScreen(widget.trip),
    );
  }

  Widget _buildScreen(TripController trip) {
    final position = switch (trip.position) {
      final current? => LatLng(current.latitude, current.longitude),
      null => null,
    };
    final showMap = position != null && trip.error == null;
    if (!showMap) _mapReady = false;
    final planner = widget.planner;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        fit: StackFit.expand, // the map keeps its size when nothing floats over it
        children: [
          Positioned.fill(
            child: switch ((trip.error, position)) {
              (final error?, _) => _LocationError(
                message: error,
                onRetry: trip.watchPosition,
                onDemoDrive: () => trip.setDemoDrive(true),
              ),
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
                  if (!trip.tripActive)
                    _SearchBar(
                      planning: planner.planning,
                      destination: switch ((planner.destinationName, planner.destination)) {
                        (final name?, _) => name,
                        (null, _?) => 'Dropped pin',
                        _ => null,
                      },
                      enabled: showMap,
                      onTap: _openSearch,
                      onClose: planner.cancel,
                      onSettings: switch (widget.settings) {
                        final settings? => () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SettingsScreen(settings: settings, trip: trip),
                          ),
                        ),
                        null => null,
                      },
                    )
                  else if (popupDanger(trip, widget.alerts) == null) // else the pop-up says it
                    StatusCard(danger: nearestDangerAhead(trip, widget.alerts), connected: trip.connected),
                  if (!trip.tripActive || trip.notice != null) ...[
                    const SizedBox(height: 10),
                    _StatusChip(trip: trip),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      // While driving it shows only after the driver moved the map.
      floatingActionButton: showMap && !(trip.tripActive && _following)
          ? FloatingActionButton.small(
              tooltip: 'Centre on my position',
              elevation: 3,
              shape: const CircleBorder(),
              onPressed: () => _centreOnCar(position),
              child: const Icon(Icons.my_location),
            )
          : null,
      bottomNavigationBar: trip.tripActive
          ? DrivingPanel(trip: trip, onReport: _report)
          : _TripSheet(
              planner: planner,
              alerts: widget.alerts,
              canStart: showMap,
              onStartTrip: _startTrip,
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
          if (hasGesture && _following) setState(() => _following = false);
        },
      ),
      children: [
        TileLayer(urlTemplate: AppConfig.tileUrl, userAgentPackageName: AppConfig.userAgent),
        CircleLayer(
          circles: [
            for (final hazard in widget.alerts.hazards.values)
              _dangerZone(
                hazard.position,
                (hazard.isConfirmedCrash ? AlertLook.crash : AlertLook.caution).background,
              ),
          ],
        ),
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
        MarkerLayer(
          markers: [
            for (final hazard in widget.alerts.hazards.values)
              Marker(
                key: ValueKey(hazard.hazardId),
                point: hazard.position,
                width: HazardMarker.size,
                height: HazardMarker.size,
                child: HazardMarker(hazard: hazard),
              ),
          ],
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

CircleMarker _dangerZone(LatLng centre, Color colour) => CircleMarker(
  point: centre,
  radius: AppConfig.dangerZoneM,
  useRadiusInMeter: true,
  color: colour.withValues(alpha: 0.14),
  borderColor: colour.withValues(alpha: 0.7),
  borderStrokeWidth: 2,
);

class _LocationError extends StatelessWidget {
  const _LocationError({required this.message, required this.onRetry, required this.onDemoDrive});

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDemoDrive;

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
            const SizedBox(height: 8),
            TextButton(onPressed: onDemoDrive, child: const Text('Try a demo drive instead')),
          ],
        ),
      ),
    );
  }
}

/// The floating search pill at the top, before a trip.
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.planning,
    required this.destination,
    required this.enabled,
    required this.onTap,
    required this.onClose,
    required this.onSettings,
  });

  final bool planning;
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
              const Icon(Icons.search, color: MapColors.blue),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  planning ? destination ?? 'Tap the map to set your destination' : 'Where to?',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, color: planning ? MapColors.text : MapColors.textMuted),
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
        switch ((trip.connected, trip.demoDrive)) {
          (false, _) => 'Connecting to the server…',
          (true, true) => 'Demo drive',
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

/// The white sheet at the bottom before a trip, like a maps app: route details and the main actions.
class _TripSheet extends StatelessWidget {
  const _TripSheet({
    required this.planner,
    required this.alerts,
    required this.canStart,
    required this.onStartTrip,
    required this.onSearch,
  });

  final RoutePlanner planner;
  final AlertController alerts;
  final bool canStart;
  final VoidCallback onStartTrip;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final planning = planner.planning;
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
              if (planning)
                _RouteSummary(planner: planner, alerts: alerts)
              else
                const Text(
                  'Get warned about crashes ahead, with or without a route.',
                  style: TextStyle(fontSize: 16, color: MapColors.textMuted),
                ),
              const SizedBox(height: 14),
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: planning
                        ? PillButton(label: 'Cancel', height: 56, onPressed: planner.cancel)
                        : PillButton(
                            label: 'Directions',
                            icon: Icons.directions,
                            height: 56,
                            onPressed: canStart ? onSearch : null,
                          ),
                  ),
                  Expanded(
                    child: PillButton(
                      label: planning ? 'Start' : 'Start trip',
                      icon: Icons.navigation,
                      filled: true,
                      height: 56,
                      onPressed: canStart && (!planning || planner.route != null) ? onStartTrip : null,
                    ),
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
    final warnings = hazardsOnRoute(route.points, alerts.hazards.values).length;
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
          switch (warnings) {
            0 => 'No crashes or stopped vehicles on this route',
            1 => '1 crash or stopped vehicle on this route',
            _ => '$warnings crashes or stopped vehicles on this route',
          },
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: warnings == 0 ? MapColors.textMuted : MapColors.danger,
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
