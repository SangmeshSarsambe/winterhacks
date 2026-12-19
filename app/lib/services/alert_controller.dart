import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config.dart';
import '../models/hazard.dart';
import '../models/hazard_alert.dart';
import 'announcer.dart';
import 'danger.dart';
import 'hazard_api.dart';
import 'phrases.dart';
import 'socket_service.dart';

/// Turns server warnings into what the driver sees and hears.
class AlertController extends ChangeNotifier {
  AlertController({required this.socketService, required this.announcer, this.hazardApi}) {
    socketService.on('alert:ahead', (data) => show(HazardAlert.fromJson(data)));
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

  /// Every known hazard, by ID.
  final hazards = <String, Hazard>{};

  /// The alert in the pop-up.
  HazardAlert? current;

  /// How many warnings have been spoken.
  int spokenCount = 0;

  /// Where the alert in the pop-up is, if known.
  Hazard? get currentHazard => hazards[current?.hazardId];
  Timer? _hideTimer;

  void show(HazardAlert alert) {
    warnings[alert.hazardId] = alert;
    // A heads-up is quiet: the status card shows it, without a pop-up or sound.
    // A less serious alert must not replace a more serious one.
    if (alert.isHeadsUp || (current != null && current!.rank > alert.rank)) {
      notifyListeners();
      return;
    }
    _popUp(alert, alertPhrase(alert));
  }

  /// Warns again about a danger the driver is still approaching fast.
  void repeat(DangerAhead danger, int speedKmh) => _popUp(danger.alert, stillFastPhrase(danger, speedKmh));

  void _popUp(HazardAlert alert, Phrase phrase) {
    current = alert;
    _hideTimer?.cancel();
    _hideTimer = Timer(AppConfig.alertDuration, hide);
    spokenCount++;
    notifyListeners();
    announcer.announce(phrase, urgent: alert.isUrgent);
  }

  /// The driver has seen it. The status card keeps showing the danger.
  void dismiss() {
    announcer.stop();
    hide();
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
