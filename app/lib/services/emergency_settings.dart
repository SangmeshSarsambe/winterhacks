import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Where settings are kept. The phone's own storage, or memory in tests.
abstract interface class SettingsStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class PhoneSettingsStore implements SettingsStore {
  final _preferences = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _preferences.getString(key);

  @override
  Future<void> write(String key, String value) => _preferences.setString(key, value);
}

/// The driver's name and who to tell after a crash. Kept on the phone, and sent only with an SOS.
class EmergencySettings extends ChangeNotifier {
  EmergencySettings({SettingsStore? store}) : _store = store ?? PhoneSettingsStore();

  final SettingsStore _store;
  String name = '';
  List<String> contacts = [];

  /// Speaks alerts in Hindi instead of English.
  bool hindiVoice = false;

  bool get isComplete => name.isNotEmpty && contacts.isNotEmpty;

  Future<void> load() async {
    name = await _store.read('name') ?? '';
    contacts = parseContacts(await _store.read('emergencyContacts') ?? '');
    hindiVoice = await _store.read('voice') == 'hi';
    notifyListeners();
  }

  Future<void> save({required String name, required List<String> contacts}) async {
    this.name = name.trim();
    this.contacts = contacts;
    await _store.write('name', this.name);
    await _store.write('emergencyContacts', contacts.join('\n'));
    notifyListeners();
  }

  Future<void> setHindiVoice(bool enabled) async {
    hindiVoice = enabled;
    notifyListeners();
    await _store.write('voice', enabled ? 'hi' : 'en');
  }

  /// Email addresses separated by commas, spaces or new lines.
  static List<String> parseContacts(String text) =>
      text.split(RegExp(r'[\s,;]+')).where((contact) => contact.isNotEmpty).toList();

  /// A problem with the typed contacts, or null if they are fine.
  static String? checkContacts(String text) {
    final contacts = parseContacts(text);
    if (contacts.isEmpty) return 'Add at least one email address.';
    if (contacts.length > AppConfig.maxEmergencyContacts) {
      return 'Add at most ${AppConfig.maxEmergencyContacts} email addresses.';
    }
    final email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    for (final contact in contacts) {
      if (!email.hasMatch(contact)) {
        return '"$contact" is not an email address. Text messages are not supported.';
      }
    }
    return null;
  }
}
