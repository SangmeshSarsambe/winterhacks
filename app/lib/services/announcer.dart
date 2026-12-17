import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:vibration/vibration.dart';

import '../config.dart';
import '../models/hazard_alert.dart';

/// Plays a sound, then reads the alert aloud, so the driver does not have to look at the phone.
class Announcer {
  final _tts = FlutterTts();
  final _player = AudioPlayer();
  int _latest = 0;

  Future<void> announce(HazardAlert alert) async {
    await stop();
    final id = ++_latest;
    // The vibration package has no web version.
    if (alert.isUrgent && !kIsWeb) Vibration.vibrate(pattern: AppConfig.alertVibrationPattern);
    await _player.play(AssetSource(alert.isUrgent ? 'urgent.wav' : 'reminder.wav'));
    await Future<void>.delayed(alert.isUrgent ? AppConfig.urgentSoundLength : AppConfig.reminderSoundLength);
    if (id != _latest) return; // stopped, or replaced by a newer alert
    await _tts.setLanguage(AppConfig.voiceLanguage);
    await _tts.speak(alert.message);
  }

  Future<void> stop() async {
    _latest++;
    if (!kIsWeb) Vibration.cancel();
    await _player.stop();
    await _tts.stop();
  }
}
