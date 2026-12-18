import 'package:flutter/material.dart';

import '../services/crash_countdown.dart';
import '../services/sos_service.dart';
import '../theme.dart';

/// Covers the app after a crash until the driver says they are OK.
class CrashCountdownScreen extends StatelessWidget {
  const CrashCountdownScreen({super.key, required this.countdown, this.sos});

  final CrashCountdown countdown;
  final SosService? sos;

  static const _sosMessages = {
    SosStatus.idle: '',
    SosStatus.sending: 'Sending SOS to your emergency contacts…',
    SosStatus.sent: 'SOS sent to your emergency contacts.',
    SosStatus.noContacts: 'No emergency contacts set, so no SOS was sent.',
    SosStatus.failed: 'Could not send the SOS.',
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([countdown, ?sos]),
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
        color: AppColors.navy,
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
                          style: TextStyle(
                            fontFamily: headingFont,
                            color: white,
                            fontSize: 44,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (seconds > 0)
                          Text(
                            '$seconds',
                            style: const TextStyle(
                              fontFamily: headingFont,
                              color: white,
                              fontSize: 150,
                              fontWeight: FontWeight.w800,
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Text(
                              [
                                _sosMessages[sos?.status ?? SosStatus.idle]!,
                                'If you need help, call 112.',
                              ].where((line) => line.isNotEmpty).join('\n'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: white, fontSize: 28),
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
                    textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 36,
                      fontWeight: FontWeight.w700,
                    ),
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
