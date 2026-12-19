import 'dart:async';
import 'dart:math';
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
import '../services/trip_background.dart';
import '../services/trip_controller.dart';
import '../theme.dart';
import '../widgets/car_dot.dart';
import '../widgets/compass.dart';
import '../widgets/driving.dart';
import '../widgets/hazard_marker.dart';
import '../widgets/pill_button.dart';
import '../widgets/switch_row.dart';
import 'place_search.dart';
import 'settings.dart';

class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({
    super.key,
    required this.trip,
    required this.planner,
    required this.alerts,
    this.settings,
    this.background,
  });

  final TripController trip;
  final RoutePlanner planner;
  final AlertController alerts;

  /// Emergency contacts, edited from the app bar. Optional in tests.
  final EmergencySettings? settings;

  /// Keeps trips running behind other apps. Optional in tests.
  final TripBackground? background;

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen> with SingleTickerProviderStateMixin {
  final _mapController = MapController();
  bool _mapReady = false;

  /// Off once the driver drags the map, until they press the centre button or leave it for a while.
  bool _following = true;
  Timer? _recentreTimer;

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
    _recentreTimer?.cancel();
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
      _recentreTimer?.cancel();
      _following = true;
      if (_mapReady) _mapController.rotate(0); // north up again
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

  /// Whether the app is now the small floating window over other apps.
  bool get _floating => widget.background?.floating.value ?? false;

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

  /// Keeps the car in the centre with the road ahead pointing up, like a navigation app.
  /// Zooms out to include the hazard while an alert shows.
  void _moveCameraTowards(LatLng car) {
    final camera = _mapController.camera;
    final trip = widget.trip;
    // The heading means nothing when standing still, so keep the last one.
    final turn = trip.isMoving ? (-trip.heading - camera.rotation + 540) % 360 - 180 : 0.0;
    final rotation = camera.rotation + turn * AppConfig.cameraEasing;

    // Pop-ups cover the lower part of the screen, including some of the map.
    final danger = _floating ? nearestDangerAhead(trip, widget.alerts) : popupDanger(trip, widget.alerts);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final mapHeight = camera.nonRotatedSize.height;
    final covered = _floating || (danger == null && trip.crashCountdown.secondsLeft == null)
        ? 0.0
        : max(0.0, screenHeight * AppConfig.popupMaxHeight - (screenHeight - mapHeight));

    var targetZoom = AppConfig.drivingZoom;
    if (danger != null) {
      final roomAhead = max(
        AppConfig.minRoomAheadPx,
        (mapHeight - covered) / 2 - AppConfig.hazardTopMarginPx,
      );
      final zoomToFit = log(_metresPerPixel(car, 0) * roomAhead / max(1.0, danger.distanceM)) / ln2;
      targetZoom = min(targetZoom, zoomToFit);
    }
    // The floating window shows little road at the usual zoom.
    if (_floating) targetZoom = min(targetZoom, AppConfig.floatingZoom);
    final zoom = lerpDouble(camera.zoom, targetZoom, AppConfig.cameraEasing)!;

    // Centre the car in the part of the map that is not covered.
    final center = covered == 0
        ? car
        : const Distance().offset(car, covered / 2 * _metresPerPixel(car, zoom), 180 - rotation);
    _mapController.moveAndRotate(_between(camera.center, center, AppConfig.cameraEasing), zoom, rotation);
  }

  /// How much ground one pixel covers, for the 256 px tiles of a web map.
  static double _metresPerPixel(LatLng at, double zoom) =>
      156543.03392 * cos(at.latitudeInRad) / pow(2, zoom);

  /// The driver moved the map: leave it there for a while, then follow the car again.
  void _onMapMoved() {
    if (_following) setState(() => _following = false);
    _recentreTimer?.cancel();
    if (widget.trip.tripActive) {
      _recentreTimer = Timer(AppConfig.recentreAfter, () {
        if (widget.trip.tripActive) setState(() => _following = true);
      });
    }
  }

  /// A reopened map keeps its old view, so always start at the car.
  void _onMapReady() {
    _mapReady = true;
    if (_carPosition.value case final car?) _mapController.move(car, AppConfig.mapZoom);
  }

  static LatLng _between(LatLng a, LatLng b, double t) =>
      LatLng(lerpDouble(a.latitude, b.latitude, t)!, lerpDouble(a.longitude, b.longitude, t)!);

  void _centreOnCar(LatLng position) {
    _recentreTimer?.cancel();
    setState(() => _following = true);
    if (!_ticker.isActive) _mapController.move(position, AppConfig.mapZoom);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.trip, widget.alerts, ?widget.background?.floating]),
      builder: (context, _) => PopScope(
        // Going back must not end a trip by closing the app.
        canPop: !widget.trip.tripActive || widget.background == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) widget.background?.leaveApp();
        },
        child: _buildScreen(widget.trip),
      ),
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
    final floating = _floating;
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
          if (floating)
            FloatingStatus(
              danger: nearestDangerAhead(trip, widget.alerts),
              connected: trip.connected,
              speedKmh: trip.speedKmh,
            )
          else
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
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
                          final settings? => () => Navigator.of(
                            context,
                          ).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(settings: settings))),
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
      floatingActionButton: floating || !showMap || (trip.tripActive && _following)
          ? null
          : trip.tripActive
          ? FloatingActionButton.extended(
              shape: const StadiumBorder(),
              onPressed: () => _centreOnCar(position),
              icon: const Icon(Icons.navigation),
              label: const Text('Recentre'),
            )
          : FloatingActionButton.small(
              tooltip: 'Centre on my position',
              shape: const CircleBorder(),
              onPressed: () => _centreOnCar(position),
              child: const Icon(Icons.near_me),
            ),
      bottomNavigationBar: floating
          ? null
          : trip.tripActive
          ? DrivingPanel(trip: trip, onReport: _report)
          : _TripSheet(
              trip: trip,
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
        // Turn it with two fingers, as in other maps apps.
        interactionOptions: const InteractionOptions(rotationThreshold: AppConfig.rotationThresholdDeg),
        onMapEvent: (event) {
          if (event is MapEventRotate && event.source != MapEventSource.mapController) _onMapMoved();
        },
        onMapReady: _onMapReady,
        onTap: (_, point) => _onMapTap(point),
        onPositionChanged: (_, hasGesture) {
          if (hasGesture) _onMapMoved();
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
                rotate: true,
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
                rotate: true, // stays upright when the map turns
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
        if (!_floating && !(widget.trip.tripActive && _following))
          Compass(onPressed: () => _mapController.rotate(0)),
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
            PillButton(label: 'Try again', filled: true, onPressed: onRetry),
            const SizedBox(height: 10),
            PillButton(label: 'Try a demo drive instead', onPressed: onDemoDrive),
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
      elevation: 4,
      shadowColor: floatingShadow,
      borderRadius: BorderRadius.circular(cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(cardRadius),
        onTap: enabled ? onTap : null,
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              const SizedBox(width: 14),
              const Icon(Icons.search, color: MapColors.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  planning ? destination ?? 'Tap the map to set your destination' : 'Where to?',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, color: planning ? MapColors.text : MapColors.textMuted),
                ),
              ),
              if (planning)
                IconButton(
                  tooltip: 'Cancel route',
                  onPressed: onClose,
                  icon: const Icon(Icons.cancel, color: MapColors.textMuted),
                )
              else if (onSettings != null)
                IconButton(
                  tooltip: 'Emergency contacts',
                  onPressed: onSettings,
                  icon: const Icon(Icons.account_circle, size: 30, color: MapColors.blue),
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
      shadowColor: floatingShadow,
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
    required this.trip,
    required this.planner,
    required this.alerts,
    required this.canStart,
    required this.onStartTrip,
    required this.onSearch,
  });

  final TripController trip;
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
      shadowColor: floatingShadow,
      borderRadius: sheetShape,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(color: MapColors.line, borderRadius: BorderRadius.circular(3)),
                ),
              ),
              const SizedBox(height: 14),
              if (planning)
                _RouteSummary(planner: planner, alerts: alerts)
              else ...[
                const Text(
                  'Ready to drive',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                ),
                const SizedBox(height: 2),
                const Text(
                  'You will be warned about crashes ahead.',
                  style: TextStyle(fontSize: 16, color: MapColors.textMuted),
                ),
              ],
              const SizedBox(height: 14),
              Material(
                color: MapColors.grouped,
                borderRadius: BorderRadius.circular(controlRadius),
                child: SwitchRow(
                  title: 'Demo drive',
                  subtitle: 'Pretend to drive on the demo road',
                  value: trip.demoDrive,
                  onChanged: trip.setDemoDrive,
                ),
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
                style: const TextStyle(
                  fontSize: 26,
                  letterSpacing: -0.6,
                  fontWeight: FontWeight.w700,
                  color: MapColors.text,
                ),
              ),
              TextSpan(
                text: '  ${(route.distanceM / 1000).toStringAsFixed(1)} km',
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
