import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/fleet_user.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';

class DriverTripHistoryScreen extends ConsumerWidget {
  final FleetUser fleetUser;

  const DriverTripHistoryScreen({super.key, required this.fleetUser});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driverId = fleetUser.driverId ?? '';
    final tripsAsync = ref.watch(driverTripsProvider(driverId));
    final fmt = DateFormat('dd MMM yyyy, hh:mm a');

    return Scaffold(
      appBar: AppBar(title: const Text('My Trip History')),
      body: tripsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (trips) {
          if (trips.isEmpty) {
            return const Center(
              child: Text('No completed trips yet.',
                  style: TextStyle(color: FleetTheme.textMuted)),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: trips.length,
            itemBuilder: (ctx, i) {
              final t = trips[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: Icon(
                    t.isActive ? Icons.play_circle : Icons.check_circle,
                    color: t.isActive
                        ? FleetTheme.greenMoving
                        : FleetTheme.navyDark,
                  ),
                  title: Text(
                    '${t.vehicleRegNo} • ${t.distanceKm.toStringAsFixed(1)} km',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    '${fmt.format(t.startTime)}\nDuration: ${formatDurationShort(t.duration)} • Max: ${t.maxSpeedKmh.toStringAsFixed(0)} km/h',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
