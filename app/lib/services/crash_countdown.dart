import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config.dart';
import 'announcer.dart';
import 'phrases.dart';

/// The "Are you OK?" countdown after a crash.
class CrashCountdown extends ChangeNotifier {
  CrashCountdown({required this.announcer});

  final Announcer announcer;

  /// Null when there is no countdown, and 0 once it has run out.
  int? secondsLeft;
  Timer? _timer;

  bool get isCounting => (secondsLeft ?? 0) > 0;

  void start() {
    _timer?.cancel();
    secondsLeft = AppConfig.crashCountdownSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      secondsLeft = secondsLeft! - 1;
      if (secondsLeft == 0) timer.cancel();
      notifyListeners();
    });
    notifyListeners();
    announcer.announce(crashCheckPhrase, urgent: true);
  }

  void cancel() {
    _timer?.cancel();
    secondsLeft = null;
    announcer.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
