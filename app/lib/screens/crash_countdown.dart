import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/crash_countdown.dart';
import '../services/sos_service.dart';
import '../theme.dart';

/// Opens the phone's dialler with the emergency number ready. The driver still presses call.
Future<void> dialEmergencyNumber() => launchUrl(Uri(scheme: 'tel', path: AppConfig.emergencyNumber));

/// After a crash, asks the driver if they are OK, over the lower part of the screen.
class CrashCountdownSheet extends StatelessWidget {
  const CrashCountdownSheet({
    super.key,
    required this.countdown,
    this.sos,
    this.onCallForHelp = dialEmergencyNumber,
  });

  final CrashCountdown countdown;
  final SosService? sos;
  final VoidCallback onCallForHelp;

  static const _sosMessages = {
    SosStatus.idle: '',
    SosStatus.sending: 'Sending SOS to your emergency contacts…',
    SosStatus.sent: 'SOS sent to your emergency contacts.',
    SosStatus.noContacts: 'No emergency contacts set, so no SOS was sent.',
    SosStatus.failed: 'Could not send the SOS.',
  };

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ListenableBuilder(
        listenable: Listenable.merge([countdown, ?sos]),
        builder: (context, _) => switch (countdown.secondsLeft) {
          null => const SizedBox.shrink(),
          final seconds => _buildSheet(context, seconds),
        },
      ),
    );
  }

  Widget _buildSheet(BuildContext context, int seconds) {
    const white = Colors.white;
    const buttonText = TextStyle(fontFamily: 'Inter', fontSize: 28, fontWeight: FontWeight.w700);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 600,
        maxHeight: MediaQuery.sizeOf(context).height * AppConfig.popupMaxHeight,
      ),
      child: Material(
        color: AppColors.navy,
        elevation: 24,
        borderRadius: sheetShape,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 340,
                      child: Column(
                        children: [
                          const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Are you OK?',
                              style: TextStyle(
                                color: white,
                                fontSize: 34,
                                letterSpacing: -0.8,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (seconds > 0)
                            Text(
                              '$seconds',
                              style: const TextStyle(
                                color: white,
                                fontSize: 80,
                                height: 1.2,
                                letterSpacing: -2,
                                fontFeatures: evenDigits,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                _sosMessages[sos?.status ?? SosStatus.idle]!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: white, fontSize: 24),
                              ),
                            ),
                          const Text(
                            'Cars behind you are being warned.',
                            style: TextStyle(color: white, fontSize: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: countdown.cancel,
                  style: FilledButton.styleFrom(
                    backgroundColor: white,
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(80),
                    textStyle: buttonText,
                  ),
                  child: const Text("I'm OK"),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onCallForHelp,
                  icon: const Icon(Icons.call, size: 28),
                  label: const Text('Call ${AppConfig.emergencyNumber}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AlertLook.crash.background,
                    foregroundColor: white,
                    minimumSize: const Size.fromHeight(60),
                    textStyle: buttonText.copyWith(fontSize: 24),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
