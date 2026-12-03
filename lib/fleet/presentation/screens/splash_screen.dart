import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/fleet_theme.dart';
import '../../core/services/fcm_service.dart';
import '../providers/fleet_providers.dart';
import 'auth/login_screen.dart';
import 'driver/driver_shell_screen.dart';
import 'owner/owner_shell_screen.dart';

class FleetSplashScreen extends ConsumerWidget {
  const FleetSplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(firebaseAuthStateProvider);

    return authAsync.when(
      loading: () => const _SplashView(),
      error: (_, _) => const FleetLoginScreen(),
      data: (fbUser) {
        if (fbUser == null) {
          return const FleetLoginScreen();
        }
        final userAsync = ref.watch(currentFleetUserProvider);
        return userAsync.when(
          loading: () => const _SplashView(),
          error: (_, _) => const FleetLoginScreen(),
          data: (fleetUser) {
            if (fleetUser == null || !fleetUser.isActive) {
              return const FleetLoginScreen();
            }
            FleetFcmService.instance
                .initialize(uid: fleetUser.uid, role: fleetUser.role);
            if (fleetUser.isOwner) {
              return const OwnerShellScreen();
            }
            return DriverShellScreen(fleetUser: fleetUser);
          },
        );
      },
    );
  }
}

class _SplashView extends StatelessWidget {
  const _SplashView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FleetTheme.navyDark,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: FleetTheme.greenMoving.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: FleetTheme.greenMoving, width: 2),
              ),
              child: const Icon(
                Icons.local_shipping_rounded,
                size: 56,
                color: FleetTheme.greenMoving,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'MACHAN FLEET',
              style: TextStyle(
                color: FleetTheme.pureWhite,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Lorry Tracking • Maintenance • Expenses',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 28),
            const CircularProgressIndicator(color: FleetTheme.greenMoving),
          ],
        ),
      ),
    );
  }
}
