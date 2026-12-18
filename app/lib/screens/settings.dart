import 'package:flutter/material.dart';

import '../services/emergency_settings.dart';

/// Your name and emergency contacts, for the SOS after a crash.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.settings});

  final EmergencySettings settings;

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
      appBar: AppBar(title: const Text('Emergency contacts')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'If the app detects a crash and you do not press "I\'m OK" within 10 seconds, '
              'it emails these people your location. They are kept on this phone and sent only then.',
              style: TextStyle(fontSize: 16),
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
              minLines: 3,
              maxLines: 6,
              validator: (text) => EmergencySettings.checkContacts(text ?? ''),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
