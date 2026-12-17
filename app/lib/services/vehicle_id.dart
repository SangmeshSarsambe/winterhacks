import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Returns this phone's anonymous ID, creating it on first launch.
Future<String> loadVehicleId() async {
  final preferences = SharedPreferencesAsync();
  final saved = await preferences.getString('vehicleId');
  if (saved != null) return saved;

  final random = Random.secure();
  final vehicleId = 'v_${List.generate(8, (_) => random.nextInt(16).toRadixString(16)).join()}';
  await preferences.setString('vehicleId', vehicleId);
  return vehicleId;
}
