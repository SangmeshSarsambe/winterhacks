import 'package:flutter/material.dart';

import '../services/emergency_settings.dart';
import '../theme.dart';
import '../widgets/pill_button.dart';
import '../widgets/switch_row.dart';

/// Emergency contacts for the SOS after a crash, and the alert voice.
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

  static InputDecoration _field(String label, {String? hint}) => InputDecoration(
    labelText: label,
    hintText: hint,
    border: InputBorder.none,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    errorStyle: const TextStyle(fontSize: 14),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        ),
        title: const Text('Emergency contacts'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Text(
              'Dhundh Kavach',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: brandFont, fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Image.asset('assets/logo.png', height: 64, semanticLabel: 'Dhundh Kavach logo'),
            const SizedBox(height: 24),
            _Section(
              note:
                  'One email per line, up to 5. If the app detects a crash and you do not press "I\'m OK" '
                  'within 10 seconds, it emails these people your location. They stay on this phone until then.',
              children: [
                TextFormField(
                  controller: _name,
                  decoration: _field('Your name'),
                  textInputAction: TextInputAction.next,
                  validator: (text) => (text ?? '').trim().isEmpty ? 'Add your name.' : null,
                ),
                TextFormField(
                  controller: _contacts,
                  decoration: _field('Email addresses', hint: 'family@example.com'),
                  keyboardType: TextInputType.multiline,
                  minLines: 2,
                  maxLines: 5,
                  validator: (text) => EmergencySettings.checkContacts(text ?? ''),
                ),
              ],
            ),
            const SizedBox(height: 16),
            PillButton(label: 'Save contacts', filled: true, onPressed: _save),
            const SizedBox(height: 32),
            _Section(
              note: "Uses your phone's Hindi voice. Without one, alerts stay in English.",
              children: [
                ListenableBuilder(
                  listenable: widget.settings,
                  builder: (context, _) => SwitchRow(
                    title: 'Hindi voice alerts',
                    subtitle: 'हिंदी में चेतावनी',
                    value: widget.settings.hindiVoice,
                    onChanged: widget.settings.setHindiVoice,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A white group of rows with an explanation below, as in iOS settings.
class _Section extends StatelessWidget {
  const _Section({required this.children, required this.note});

  final List<Widget> children;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(controlRadius),
          child: Column(
            children: [
              for (final (index, child) in children.indexed) ...[
                if (index > 0) const Divider(height: 1, thickness: 0.5, indent: 16, color: MapColors.line),
                child,
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(note, style: const TextStyle(fontSize: 14, color: MapColors.textMuted)),
        ),
      ],
    );
  }
}
