import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../../core/services/background_gps_service.dart';
import '../../../domain/models/fleet_user.dart';
import '../../../domain/models/vehicle_model.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';

class AssignedVehicleScreen extends ConsumerStatefulWidget {
  final FleetUser fleetUser;
  final VoidCallback onOpenActiveTrip;

  const AssignedVehicleScreen({
    super.key,
    required this.fleetUser,
    required this.onOpenActiveTrip,
  });

  @override
  ConsumerState<AssignedVehicleScreen> createState() =>
      _AssignedVehicleScreenState();
}

class _AssignedVehicleScreenState extends ConsumerState<AssignedVehicleScreen> {
  bool _starting = false;

  Future<void> _startTrip(VehicleModel vehicle) async {
    final driverId = widget.fleetUser.driverId;
    if (driverId == null || driverId.isEmpty) return;

    final consent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start Trip & GPS Tracking'),
        content: Text(
          'Starting a trip for ${vehicle.registrationNumber} will enable background GPS tracking (10-15s while moving, adaptive when idle) until you tap End Trip.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Allow & Start Trip'),
          ),
        ],
      ),
    );
    if (consent != true) return;

    setState(() => _starting = true);
    try {
      final hasPerm =
          await BackgroundGpsService.instance.ensureLocationPermissions();
      if (!hasPerm) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Location permission & GPS service must be enabled to start a trip.'),
              backgroundColor: FleetTheme.redOffline,
            ),
          );
        }
        return;
      }

      Position? startPos;
      try {
        startPos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 8),
        );
      } catch (_) {}

      final trip = await ref.read(tripRepositoryProvider).startTrip(
            vehicleId: vehicle.id,
            driverId: driverId,
            startLat: startPos?.latitude,
            startLng: startPos?.longitude,
          );

      await BackgroundGpsService.instance.startTripTracking(
        tripId: trip.id,
        vehicleId: vehicle.id,
        vehicleRegNo: vehicle.registrationNumber,
        driverId: driverId,
        driverName: widget.fleetUser.name,
        overspeedLimitKmh: vehicle.overspeedLimitKmh,
      );

      widget.onOpenActiveTrip();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Could not start trip: $e'),
              backgroundColor: FleetTheme.redOffline),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicleId = widget.fleetUser.assignedVehicleId;
    final fmt = DateFormat('dd MMM yyyy');

    return Scaffold(
      appBar: AppBar(title: const Text('My Assigned Lorry')),
      body: vehicleId == null || vehicleId.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No lorry is currently assigned to your account. Contact the Fleet Owner.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: FleetTheme.textMuted, fontSize: 15),
                ),
              ),
            )
          : ref.watch(vehicleByIdProvider(vehicleId)).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
                data: (vehicle) {
                  if (vehicle == null) {
                    return const Center(
                        child: Text('Assigned lorry record not found.'));
                  }
                  final hasActiveTrip = vehicle.activeTripId != null;

                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: FleetTheme.navyDark,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  vehicle.registrationNumber,
                                  style: const TextStyle(
                                    color: FleetTheme.pureWhite,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                StatusBadge(status: vehicle.effectiveStatus),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${vehicle.model} • ${vehicle.capacityTons.toStringAsFixed(0)} Tons',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13),
                            ),
                            const SizedBox(height: 16),
                            if (hasActiveTrip)
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: widget.onOpenActiveTrip,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: FleetTheme.greenMoving,
                                    foregroundColor: FleetTheme.navyDark,
                                  ),
                                  icon: const Icon(Icons.gps_fixed_rounded),
                                  label: const Text('VIEW ACTIVE TRIP'),
                                ),
                              )
                            else
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: _starting
                                      ? null
                                      : () => _startTrip(vehicle),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: FleetTheme.greenMoving,
                                    foregroundColor: FleetTheme.navyDark,
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: Text(
                                      _starting ? 'STARTING...' : 'START TRIP'),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Lorry Details',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16)),
                              const SizedBox(height: 10),
                              _row('Odometer',
                                  '${vehicle.odometerKm.toStringAsFixed(0)} km'),
                              _row('Overspeed Alert',
                                  '${vehicle.overspeedLimitKmh.toStringAsFixed(0)} km/h'),
                              _row(
                                'Insurance Expiry',
                                vehicle.insuranceExpiry != null
                                    ? fmt.format(vehicle.insuranceExpiry!)
                                    : 'Not set',
                              ),
                              _row(
                                'Fitness Expiry',
                                vehicle.fitnessExpiry != null
                                    ? fmt.format(vehicle.fitnessExpiry!)
                                    : 'Not set',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
    );
  }

  Widget _row(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(color: FleetTheme.textMuted)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
