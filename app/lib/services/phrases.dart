import '../models/hazard_alert.dart';
import 'danger.dart';

/// Something the app says aloud, in both voice languages.
class Phrase {
  const Phrase({required this.english, required this.hindi});

  final String english;
  final String hindi;
}

const crashCheckPhrase = Phrase(
  english: 'Crash detected. Are you OK?',
  hindi: 'दुर्घटना का पता चला है। क्या आप ठीक हैं?',
);

/// For a warning that has just arrived.
Phrase alertPhrase(HazardAlert alert) {
  final inCrashZone = alert.isUrgent && alert.type == 'crash' && alert.confirmed;
  final ahead =
      'आगे ${_hindiDistance(alert.distanceM.toDouble())} पर ${_hindiEvent(alert.type, alert.confirmed)}।';
  return Phrase(
    english: inCrashZone ? 'Entering crash zone. ${alert.message}' : alert.message,
    hindi: [
      if (inCrashZone) 'आप दुर्घटना क्षेत्र में जा रहे हैं।',
      ahead,
      if (alert.isUrgent) 'धीमे चलें।',
    ].join(' '),
  );
}

/// For a driver who was warned but is still going fast.
Phrase stillFastPhrase(DangerAhead danger, int speedKmh) => Phrase(
  english:
      '${danger.hazard.name} ${formatDistance(danger.distanceM)} ahead. You are still at $speedKmh. Slow down.',
  hindi:
      'आगे ${_hindiDistance(danger.distanceM)} पर '
      '${_hindiEvent(danger.hazard.type, danger.hazard.confirmed)}। '
      'आपकी रफ़्तार अब भी $speedKmh है। धीमे चलें।',
);

String _hindiEvent(String type, bool confirmed) => switch ((type, confirmed)) {
  ('stopped', _) => 'गाड़ी रुकी है',
  (_, true) => 'दुर्घटना हुई है',
  _ => 'दुर्घटना की आशंका है',
};

String _hindiDistance(double metres) =>
    metres >= 1000 ? '${(metres / 1000).toStringAsFixed(1)} किलोमीटर' : '${(metres / 10).round() * 10} मीटर';
