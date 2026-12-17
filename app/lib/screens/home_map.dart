import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../services/trip_controller.dart';

class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({super.key, required this.trip});

  final TripController trip;

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen> {
  final _mapController = MapController();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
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
    return Scaffold(
      appBar: AppBar(title: const Text('Dhundh Kavach')),
      body: switch ((trip.error, position)) {
        (final error?, _) => _LocationError(message: error, onRetry: trip.watchPosition),
        (_, final position?) => _buildMap(position),
        _ => const Center(child: Text('Finding your location…')),
      },
      floatingActionButton: showMap
          ? FloatingActionButton(
              tooltip: 'Centre on my position',
              onPressed: () => _mapController.move(position, AppConfig.mapZoom),
              child: const Icon(Icons.my_location),
            )
          : null,
      bottomNavigationBar: showMap || trip.tripActive ? _TripPanel(trip: trip) : null,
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

class _TripPanel extends StatelessWidget {
  const _TripPanel({required this.trip});

  final TripController trip;

  @override
  Widget build(BuildContext context) {
    final status = switch ((trip.connected, trip.tripActive)) {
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
            Text(status, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: trip.tripActive ? trip.endTrip : trip.startTrip,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              child: Text(trip.tripActive ? 'End trip' : 'Start trip'),
            ),
          ],
        ),
      ),
    );
  }
}
