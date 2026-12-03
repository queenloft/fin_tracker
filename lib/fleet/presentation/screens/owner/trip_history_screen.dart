import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';
import 'trip_playback_screen.dart';

class TripHistoryScreen extends ConsumerStatefulWidget {
  const TripHistoryScreen({super.key});

  @override
  ConsumerState<TripHistoryScreen> createState() => _TripHistoryScreenState();
}

class _TripHistoryScreenState extends ConsumerState<TripHistoryScreen> {
  String? _selectedVehicleId;

  @override
  Widget build(BuildContext context) {
    final vehicles = ref.watch(vehiclesStreamProvider).valueOrNull ?? const [];
    final tripsAsync = ref.watch(allTripsStreamProvider);
    final fmt = DateFormat('dd MMM yyyy, hh:mm a');

    return Scaffold(
      appBar: AppBar(title: const Text('Trip History')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _chip('All Lorries', null),
                ...vehicles.map((v) => _chip(v.registrationNumber, v.id)),
              ],
            ),
          ),
          Expanded(
            child: tripsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (trips) {
                final filtered = _selectedVehicleId == null
                    ? trips
                    : trips
                        .where((t) => t.vehicleId == _selectedVehicleId)
                        .toList();
                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('No trips recorded yet.',
                        style: TextStyle(color: FleetTheme.textMuted)),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final t = filtered[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(14),
                        leading: CircleAvatar(
                          backgroundColor: t.isActive
                              ? FleetTheme.greenMoving.withValues(alpha: 0.15)
                              : FleetTheme.navyDark.withValues(alpha: 0.1),
                          child: Icon(
                            t.isActive
                                ? Icons.play_arrow_rounded
                                : Icons.flag_rounded,
                            color: t.isActive
                                ? FleetTheme.greenMoving
                                : FleetTheme.navyDark,
                          ),
                        ),
                        title: Text(
                          '${t.vehicleRegNo} • ${t.distanceKm.toStringAsFixed(1)} km',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 3),
                            Text('Driver: ${t.driverName}'),
                            Text(
                              '${fmt.format(t.startTime)} • Dur: ${formatDurationShort(t.duration)}',
                              style: const TextStyle(
                                  fontSize: 12, color: FleetTheme.textMuted),
                            ),
                            Text(
                              'Max: ${t.maxSpeedKmh.toStringAsFixed(0)} km/h • Stops: ${t.stopCount}',
                              style: const TextStyle(
                                  fontSize: 12, color: FleetTheme.textMuted),
                            ),
                          ],
                        ),
                        trailing: const Icon(Icons.route_rounded),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TripPlaybackScreen(trip: t),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String? id) {
    final sel = _selectedVehicleId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: sel,
        onSelected: (_) => setState(() => _selectedVehicleId = id),
        selectedColor: FleetTheme.navyDark,
        labelStyle: TextStyle(
          color: sel ? FleetTheme.pureWhite : FleetTheme.textDark,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
