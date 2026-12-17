import 'package:flutter/material.dart';

import 'screens/home_map.dart';
import 'services/location_service.dart';

void main() {
  runApp(const DhundhKavachApp());
}

class DhundhKavachApp extends StatelessWidget {
  const DhundhKavachApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dhundh Kavach',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF16202B))),
      home: HomeMapScreen(locationService: LocationService()),
    );
  }
}
