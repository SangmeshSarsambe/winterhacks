import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../services/location_service.dart';

class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({super.key, required this.locationService});

  final LocationService locationService;

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen> {
  final _mapController = MapController();
  StreamSubscription<Position>? _subscription;
  LatLng? _position;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startWatching();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  void _startWatching() {
    _subscription?.cancel();
    _subscription = widget.locationService.watchPosition().listen(
      (position) => setState(() {
        _position = LatLng(position.latitude, position.longitude);
        _error = null;
      }),
      onError: (Object error) => setState(() {
        _error = error is LocationException ? error.message : 'Could not get your location.';
      }),
    );
  }

  void _retry() {
    setState(() => _error = null);
    _startWatching();
  }

  @override
  Widget build(BuildContext context) {
    final position = _position;
    return Scaffold(
      appBar: AppBar(title: const Text('Dhundh Kavach')),
      body: switch ((_error, position)) {
        (final error?, _) => _LocationError(message: error, onRetry: _retry),
        (_, final position?) => _buildMap(position),
        _ => const Center(child: Text('Finding your location…')),
      },
      floatingActionButton: position == null || _error != null
          ? null
          : FloatingActionButton(
              tooltip: 'Centre on my position',
              onPressed: () => _mapController.move(position, AppConfig.mapZoom),
              child: const Icon(Icons.my_location),
            ),
    );
  }

  Widget _buildMap(LatLng position) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(initialCenter: position, initialZoom: AppConfig.mapZoom),
      children: [
        TileLayer(urlTemplate: AppConfig.tileUrl, userAgentPackageName: AppConfig.userAgent),
        CircleLayer(
          circles: [
            CircleMarker(
              point: position,
              radius: 10,
              color: Colors.blue,
              borderColor: Colors.white,
              borderStrokeWidth: 3,
            ),
          ],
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
