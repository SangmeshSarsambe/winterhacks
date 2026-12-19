import 'package:flutter/material.dart';

import '../services/emergency_settings.dart';
import '../services/trip_controller.dart';
import '../theme.dart';

/// Emergency contacts for the SOS after a crash, the alert voice, and demo drive.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.settings, this.trip});

  final EmergencySettings settings;

  /// For the demo drive switch. Optional in tests.
  final TripController? trip;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.settings.name);
  late final _contacts = TextEditingController(text: widget.settings.contacts.join('\n'));

  @override
  void dispose() {
    _name.dispose();
    _contacts.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await widget.settings.save(name: _name.text, contacts: EmergencySettings.parseContacts(_contacts.text));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Emergency contacts'), backgroundColor: Colors.white),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            const Text(
              'Dhundh Kavach',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: headingFont, fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Image.asset('assets/logo.png', height: 72, semanticLabel: 'Dhundh Kavach logo'),
            const SizedBox(height: 20),
            const Text(
              'If the app detects a crash and you do not press "I\'m OK" within 10 seconds, '
              'it emails these people your location. They are kept on this phone and sent only then.',
              style: TextStyle(fontSize: 16, color: MapColors.textMuted),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Your name', border: OutlineInputBorder()),
              textInputAction: TextInputAction.next,
              validator: (text) => (text ?? '').trim().isEmpty ? 'Add your name.' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _contacts,
              decoration: const InputDecoration(
                labelText: 'Email addresses',
                hintText: 'family@example.com\nfriend@example.com',
                helperText: 'One per line, up to 5',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.emailAddress,
              minLines: 2,
              maxLines: 5,
              validator: (text) => EmergencySettings.checkContacts(text ?? ''),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              child: const Text('Save contacts'),
            ),
            const Divider(height: 48),
            ListenableBuilder(
              listenable: widget.settings,
              builder: (context, _) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hindi voice alerts'),
                subtitle: const Text("Uses your phone's Hindi voice. Without one, alerts stay in English."),
                value: widget.settings.hindiVoice,
                onChanged: widget.settings.setHindiVoice,
              ),
            ),
            if (widget.trip case final trip?)
              ListenableBuilder(
                listenable: trip,
                builder: (context, _) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Demo drive'),
                  subtitle: const Text('Pretend to drive on the demo road, to try the app without moving'),
                  value: trip.demoDrive,
                  onChanged: trip.tripActive ? null : trip.setDemoDrive,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
