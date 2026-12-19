import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:vibration/vibration.dart';

import '../config.dart';
import 'emergency_settings.dart';
import 'phrases.dart';

/// Plays a sound, then reads the message aloud, so the driver does not have to look at the phone.
///
/// On Android the sound plays as an alarm, so silent mode does not mute it, and the alarm and
/// voice volume go up to full for the alert, then back to where the driver had them.
class Announcer {
  Announcer(this._settings) {
    if (!_android) return;
    _player.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          usageType: AndroidUsageType.alarm,
          contentType: AndroidContentType.sonification,
          audioFocus: AndroidAudioFocus.gainTransient,
        ),
      ),
    );
    _tts.awaitSpeakCompletion(true); // to know when to put the volume back
  }

  static const _volume = MethodChannel('dhundh_kavach/alert_volume');
  static final _android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final EmergencySettings _settings;
  final _tts = FlutterTts();
  final _player = AudioPlayer();
  int _latest = 0;

  Future<void> announce(Phrase phrase, {required bool urgent}) async {
    await stop();
    final id = ++_latest;
    if (_android) await _volume.invokeMethod<void>('raise');
    // The vibration package has no web version.
    if (urgent && !kIsWeb) Vibration.vibrate(pattern: AppConfig.alertVibrationPattern);
    await _player.play(AssetSource(urgent ? 'urgent.wav' : 'reminder.wav'), volume: 1);
    await Future<void>.delayed(urgent ? AppConfig.urgentSoundLength : AppConfig.reminderSoundLength);
    if (id != _latest) return; // stopped, or replaced by a newer alert
    // Falls back to English on a phone without a Hindi voice.
    final hindi = _settings.hindiVoice && await _tts.isLanguageAvailable('hi-IN') == true;
    await _tts.setLanguage(hindi ? 'hi-IN' : 'en-IN');
    await _tts.setVolume(1);
    await _tts.speak(hindi ? phrase.hindi : phrase.english);
    if (id == _latest && _android) await _volume.invokeMethod<void>('restore');
  }

  Future<void> stop() async {
    _latest++;
    if (!kIsWeb) Vibration.cancel();
    await _player.stop();
    await _tts.stop();
    if (_android) await _volume.invokeMethod<void>('restore');
  }
}
