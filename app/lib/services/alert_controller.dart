import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config.dart';
import '../models/hazard.dart';
import '../models/hazard_alert.dart';
import 'announcer.dart';
import 'socket_service.dart';

/// Turns server warnings into what the driver sees and hears.
class AlertController extends ChangeNotifier {
  AlertController({required SocketService socketService, required this.announcer}) {
    socketService.on('alert:ahead', (data) => show(HazardAlert.fromJson(data)));
    socketService.on('hazard:new', (data) => _onHazard(Hazard.fromJson(data)));
    socketService.on('hazard:cleared', (data) => _onCleared(data['hazardId'] as String));
  }

  final Announcer announcer;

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

  void _onCleared(String hazardId) {
    hazards.remove(hazardId);
    notifyListeners();
    if (current?.hazardId != hazardId) return;
    announcer.stop();
    hide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }
}
