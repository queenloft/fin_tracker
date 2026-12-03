import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/vehicle_model.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/vehicle_card.dart';
import 'alerts_screen.dart';
import 'expenses_screen.dart';
import 'maintenance_screen.dart';
import 'reports_screen.dart';
import 'vehicle_details_screen.dart';

class OwnerDashboardScreen extends ConsumerWidget {
  final VoidCallback onOpenLiveMap;
  final void Function(String vehicleId) onOpenVehicleMap;
  final void Function(int tabIndex) onOpenTab;

  const OwnerDashboardScreen({
    super.key,
    required this.onOpenLiveMap,
    required this.onOpenVehicleMap,
    required this.onOpenTab,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehiclesAsync = ref.watch(vehiclesStreamProvider);
    final unreadAlerts = ref.watch(unreadAlertCountProvider);
    final expenses = ref.watch(allExpensesStreamProvider).valueOrNull ?? const [];
    final maintenance =
        ref.watch(allMaintenanceStreamProvider).valueOrNull ?? const [];

    final now = DateTime.now();
    final monthExpenses = expenses
        .where((e) =>
            e.expenseDate.year == now.year && e.expenseDate.month == now.month)
        .fold<double>(0, (sum, e) => sum + e.amount);

    final dueSoonCount =
        maintenance.where((m) => m.status != 'completed' || m.isDueSoon).length;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Machan Fleet Control'),
            Text(
              'Live Lorry Operations & Maintenance',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AlertsScreen()),
            ),
            icon: Badge(
              isLabelVisible: unreadAlerts > 0,
              label: Text('$unreadAlerts'),
              backgroundColor: FleetTheme.redOffline,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      body: vehiclesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error loading fleet: $e')),
        data: (vehicles) {
          final moving = vehicles
              .where((v) => v.effectiveStatus == VehicleStatus.moving)
              .length;
          final idle = vehicles
              .where((v) => v.effectiveStatus == VehicleStatus.idle)
              .length;
          final parked = vehicles
              .where((v) => v.effectiveStatus == VehicleStatus.parked)
              .length;
          final offline = vehicles
              .where((v) => v.effectiveStatus == VehicleStatus.offline)
              .length;

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(vehiclesStreamProvider);
              await Future.delayed(const Duration(milliseconds: 400));
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Dark Navy Fleet Status Summary Header
                Container(
                  padding: const EdgeInsets.all(16),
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
                            'Active Fleet (${vehicles.length} Lorries)',
                            style: const TextStyle(
                              color: FleetTheme.pureWhite,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: onOpenLiveMap,
                            icon: const Icon(Icons.map_rounded,
                                size: 16, color: FleetTheme.greenMoving),
                            label: const Text(
                              'Live Map',
                              style: TextStyle(color: FleetTheme.greenMoving),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _statusCount('Moving', moving, FleetTheme.greenMoving),
                          _statusCount('Idle', idle, FleetTheme.amberIdle),
                          _statusCount('Parked', parked, FleetTheme.blueParked),
                          _statusCount('Offline', offline, FleetTheme.redOffline),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Quick Expense & Maintenance Summary Row
                Row(
                  children: [
                    Expanded(
                      child: _quickStatCard(
                        context,
                        title: 'Month Expenses',
                        value: '₹${monthExpenses.toStringAsFixed(0)}',
                        icon: Icons.currency_rupee_rounded,
                        color: FleetTheme.greenMoving,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ExpensesScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _quickStatCard(
                        context,
                        title: 'Maintenance',
                        value: '$dueSoonCount Items',
                        icon: Icons.build_rounded,
                        color: FleetTheme.amberIdle,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const MaintenanceScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _quickStatCard(
                        context,
                        title: 'Reports',
                        value: 'Analytics',
                        icon: Icons.bar_chart_rounded,
                        color: FleetTheme.navyLight,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ReportsScreen()),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Your Lorries',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: FleetTheme.textDark,
                      ),
                    ),
                    TextButton(
                      onPressed: () => onOpenTab(2),
                      child: const Text('View All'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                if (vehicles.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('No lorries configured yet.'),
                      ),
                    ),
                  )
                else
                  ...vehicles.map(
                    (v) => VehicleCard(
                      vehicle: v,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VehicleDetailsScreen(vehicleId: v.id),
                        ),
                      ),
                      onTrackMap: () => onOpenVehicleMap(v.id),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _statusCount(String label, int count, Color color) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: FleetTheme.pureWhite, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickStatCard(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 8),
              Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: FleetTheme.textDark,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  color: FleetTheme.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
