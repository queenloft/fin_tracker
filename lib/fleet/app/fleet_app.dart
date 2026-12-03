import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../presentation/screens/splash_screen.dart';
import 'fleet_theme.dart';

class LorryFleetApp extends StatelessWidget {
  const LorryFleetApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      child: MaterialApp(
        title: 'Machan Lorry Fleet',
        debugShowCheckedModeBanner: false,
        theme: FleetTheme.lightTheme,
        home: const FleetSplashScreen(),
      ),
    );
  }
}
