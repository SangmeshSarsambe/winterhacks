import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config.dart';
import '../models/hazard.dart';
import '../models/hazard_alert.dart';
import 'announcer.dart';
import 'hazard_api.dart';
import 'socket_service.dart';

/// Turns server warnings into what the driver sees and hears.
class AlertController extends ChangeNotifier {
  AlertController({required this.socketService, required this.announcer, this.hazardApi}) {
    socketService.on('alert:ahead', (data) => show(HazardAlert.fromJson(data)));
    socketService.on('visibility:changed', (data) => _onVisibility(data['category'] as String));
    socketService.connected.addListener(_onConnectionChanged);
    _onConnectionChanged();
    socketService.on('hazard:new', (data) => _onHazard(Hazard.fromJson(data)));
    socketService.on('hazard:cleared', (data) => _onCleared(data['hazardId'] as String));
  }

  final SocketService socketService;
  final Announcer announcer;

  /// Loads the hazards reported before the app connected. Optional in tests.
  final HazardApi? hazardApi;

  /// The latest warning about each hazard, by hazard ID.
  final warnings = <String, HazardAlert>{};

  /// The visibility category set on the server, if known.
  String? visibility;

  /// Every known hazard, by ID.
  final hazards = <String, Hazard>{};

  /// The alert on screen.
  HazardAlert? current;

  /// Where the alert on screen is, if known.
  Hazard? get currentHazard => hazards[current?.hazardId];
  Timer? _hideTimer;

  void show(HazardAlert alert) {
    // A reminder must not replace an urgent alert.
    if (current != null && current!.isUrgent && !alert.isUrgent) return;
    current = alert;
    warnings[alert.hazardId] = alert;
    _hideTimer?.cancel();
    _hideTimer = Timer(AppConfig.alertDuration, hide);
    notifyListeners();
    announcer.announce(alert.message, urgent: alert.isUrgent);
  }

  void hide() {
    _hideTimer?.cancel();
    current = null;
    notifyListeners();
  }

  void _onHazard(Hazard hazard) {
    hazards[hazard.hazardId] = hazard;
    notifyListeners();
  }

  /// On every connection, because hazards may have changed while offline.
  Future<void> _onConnectionChanged() async {
    final api = hazardApi;
    if (api == null || !socketService.connected.value) return;
    try {
      final latest = await api.fetchAll();
      hazards
        ..clear()
        ..addEntries(latest.map((hazard) => MapEntry(hazard.hazardId, hazard)));
      warnings.removeWhere((hazardId, _) => !hazards.containsKey(hazardId));
      notifyListeners();
    } catch (problem) {
      debugPrint('Could not load hazards: $problem');
    }
  }

  void _onVisibility(String category) {
    visibility = category;
    notifyListeners();
  }

  void _onCleared(String hazardId) {
    hazards.remove(hazardId);
    warnings.remove(hazardId);
    notifyListeners();
    if (current?.hazardId != hazardId) return;
    announcer.stop();
    hide();
  }

  @override
  void dispose() {
    socketService.connected.removeListener(_onConnectionChanged);
    _hideTimer?.cancel();
    super.dispose();
  }
}
