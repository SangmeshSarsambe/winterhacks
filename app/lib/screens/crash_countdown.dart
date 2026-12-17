import 'package:flutter/material.dart';

import '../services/crash_countdown.dart';

/// Covers the app after a crash until the driver says they are OK.
class CrashCountdownScreen extends StatelessWidget {
  const CrashCountdownScreen({super.key, required this.countdown});

  final CrashCountdown countdown;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: countdown,
      builder: (context, _) => switch (countdown.secondsLeft) {
        null => const SizedBox.shrink(),
        final seconds => _buildScreen(seconds),
      },
    );
  }

  Widget _buildScreen(int seconds) {
    const white = Colors.white;
    return Positioned.fill(
      child: Material(
        color: const Color(0xFF16202B),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        const Text(
                          'Are you OK?',
                          style: TextStyle(color: white, fontSize: 48, fontWeight: FontWeight.w700),
                        ),
                        if (seconds > 0)
                          Text(
                            '$seconds',
                            style: const TextStyle(color: white, fontSize: 160, fontWeight: FontWeight.w700),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Text(
                              'If you need help, call 112.',
                              style: TextStyle(color: white, fontSize: 28),
                            ),
                          ),
                        const Text(
                          'Cars behind you are being warned.',
                          style: TextStyle(color: white, fontSize: 20),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: countdown.cancel,
                  style: FilledButton.styleFrom(
                    backgroundColor: white,
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(120),
                    textStyle: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700),
                  ),
                  child: const Text("I'm OK"),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
