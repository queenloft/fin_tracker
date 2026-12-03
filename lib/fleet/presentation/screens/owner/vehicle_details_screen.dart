import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/fleet_expense.dart';
import '../../../domain/models/vehicle_model.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';
import 'expenses_screen.dart';
import 'maintenance_screen.dart';
import 'trip_playback_screen.dart';

class VehicleDetailsScreen extends ConsumerWidget {
  final String vehicleId;

  const VehicleDetailsScreen({super.key, required this.vehicleId});

  Future<void> _showAssignDriverDialog(
      BuildContext context, WidgetRef ref, VehicleModel vehicle) async {
    final drivers = ref.read(driversStreamProvider).valueOrNull ?? const [];
    final activeDrivers = drivers.where((d) => d.isActive).toList();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Assign Driver • ${vehicle.registrationNumber}'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (vehicle.currentDriverId != null)
                ListTile(
                  leading:
                      const Icon(Icons.person_off, color: FleetTheme.redOffline),
                  title: const Text('Unassign Current Driver'),
                  onTap: () async {
                    await ref
                        .read(fleetRepositoryProvider)
                        .unassignDriverFromVehicle(vehicle.id);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
              ...activeDrivers.map((d) => ListTile(
                    leading: CircleAvatar(
                      backgroundColor: FleetTheme.navyDark,
                      foregroundColor: FleetTheme.pureWhite,
                      child: Text(d.name.isNotEmpty ? d.name[0] : '?'),
                    ),
                    title: Text(d.name),
                    subtitle: Text(
                      '${d.mobileNumber}'
                      '${d.assignedVehicleRegNo != null ? ' • On ${d.assignedVehicleRegNo}' : ''}',
                    ),
                    trailing: d.id == vehicle.currentDriverId
                        ? const Icon(Icons.check_circle,
                            color: FleetTheme.greenMoving)
                        : null,
                    onTap: () async {
                      await ref
                          .read(fleetRepositoryProvider)
                          .assignDriverToVehicle(
                            vehicleId: vehicle.id,
                            driverId: d.id,
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  )),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicleAsync = ref.watch(vehicleByIdProvider(vehicleId));
    final trips = ref.watch(vehicleTripsProvider(vehicleId)).valueOrNull ?? const [];
    final maint =
        ref.watch(vehicleMaintenanceProvider(vehicleId)).valueOrNull ?? const [];
    final expenses =
        ref.watch(vehicleExpensesProvider(vehicleId)).valueOrNull ?? const [];

    return vehicleAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (vehicle) {
        if (vehicle == null) {
          return const Scaffold(body: Center(child: Text('Lorry not found')));
        }

        final fmt = DateFormat('dd MMM yyyy');
        final totalMaint = maint.fold<double>(0, (s, r) => s + r.cost);
        final totalExp = expenses.fold<double>(0, (s, e) => s + e.amount);

        return Scaffold(
          appBar: AppBar(title: Text(vehicle.registrationNumber)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${vehicle.model} (${vehicle.year})',
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w800),
                            ),
                          ),
                          StatusBadge(status: vehicle.effectiveStatus),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _kv('Capacity', '${vehicle.capacityTons} Tons (${vehicle.fuelType})'),
                      _kv('Odometer', '${vehicle.odometerKm.toStringAsFixed(0)} km'),
                      _kv('Overspeed Limit',
                          '${vehicle.overspeedLimitKmh.toStringAsFixed(0)} km/h'),
                      _kv('Insurance',
                          '${vehicle.insuranceProvider} (${vehicle.insurancePolicyNo})'),
                      _kv(
                        'Insurance Expiry',
                        vehicle.insuranceExpiry != null
                            ? fmt.format(vehicle.insuranceExpiry!)
                            : 'Not set',
                      ),
                      _kv(
                        'Fitness / Permit',
                        '${vehicle.fitnessExpiry != null ? fmt.format(vehicle.fitnessExpiry!) : '-'} / '
                            '${vehicle.permitExpiry != null ? fmt.format(vehicle.permitExpiry!) : '-'}',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Assigned Driver Card
              Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: FleetTheme.navyDark,
                    child: Icon(Icons.person, color: FleetTheme.pureWhite),
                  ),
                  title: Text(
                    vehicle.currentDriverName ?? 'No Driver Assigned',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(vehicle.currentDriverMobile ?? 'Tap Assign'),
                  trailing: ElevatedButton(
                    onPressed: () =>
                        _showAssignDriverDialog(context, ref, vehicle),
                    child: const Text('Assign'),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Cost Summary Row
              Row(
                children: [
                  Expanded(
                    child: Card(
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                MaintenanceScreen(initialVehicleId: vehicle.id),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Maintenance',
                                  style: TextStyle(
                                      color: FleetTheme.textMuted, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text('₹${totalMaint.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800, fontSize: 18)),
                              Text('${maint.length} records',
                                  style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Card(
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ExpensesScreen(initialVehicleId: vehicle.id),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Running Expenses',
                                  style: TextStyle(
                                      color: FleetTheme.textMuted, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text('₹${totalExp.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800, fontSize: 18)),
                              Text('${expenses.length} entries',
                                  style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              const Text('Recent Trips',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (trips.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No trips recorded for this lorry yet.'),
                  ),
                )
              else
                ...trips.take(5).map((t) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          t.isActive
                              ? Icons.play_circle_fill
                              : Icons.check_circle,
                          color: t.isActive
                              ? FleetTheme.greenMoving
                              : FleetTheme.navyDark,
                        ),
                        title: Text(
                            '${t.distanceKm.toStringAsFixed(1)} km • ${t.driverName}'),
                        subtitle: Text(
                            '${DateFormat('dd MMM, hh:mm a').format(t.startTime)} • Max ${t.maxSpeedKmh.toStringAsFixed(0)} km/h'),
                        trailing: const Icon(Icons.route_rounded),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TripPlaybackScreen(trip: t),
                          ),
                        ),
                      ),
                    )),

              const SizedBox(height: 14),
              const Text('Recent Expenses',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (expenses.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No expenses recorded for this lorry yet.'),
                  ),
                )
              else
                ...expenses.take(5).map((e) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(FleetExpense.labelForCategory(e.category)),
                        subtitle: Text(
                            '${DateFormat('dd MMM').format(e.expenseDate)} • ${e.description}'),
                        trailing: Text(
                          '₹${e.amount.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    )),
            ],
          ),
        );
      },
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: FleetTheme.textMuted, fontSize: 13)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
