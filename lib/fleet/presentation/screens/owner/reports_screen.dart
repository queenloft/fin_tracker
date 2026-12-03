import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/fleet_expense.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _period = 'weekly'; // daily | weekly | monthly

  @override
  Widget build(BuildContext context) {
    final vehicles = ref.watch(vehiclesStreamProvider).valueOrNull ?? const [];
    final trips = ref.watch(allTripsStreamProvider).valueOrNull ?? const [];
    final expenses = ref.watch(allExpensesStreamProvider).valueOrNull ?? const [];
    final maint =
        ref.watch(allMaintenanceStreamProvider).valueOrNull ?? const [];

    final now = DateTime.now();
    final cutoff = _period == 'daily'
        ? DateTime(now.year, now.month, now.day)
        : (_period == 'weekly'
            ? now.subtract(const Duration(days: 7))
            : DateTime(now.year, now.month, 1));

    final periodTrips =
        trips.where((t) => !t.startTime.isBefore(cutoff)).toList();
    final periodExpenses =
        expenses.where((e) => !e.expenseDate.isBefore(cutoff)).toList();
    final periodMaint =
        maint.where((m) => !m.serviceDate.isBefore(cutoff)).toList();

    final totalDistance =
        periodTrips.fold<double>(0, (s, t) => s + t.distanceKm);
    final totalParkedSec =
        periodTrips.fold<int>(0, (s, t) => s + t.parkedDurationSec);
    final totalExpCost =
        periodExpenses.fold<double>(0, (s, e) => s + e.amount);
    final totalMaintCost =
        periodMaint.fold<double>(0, (s, m) => s + m.cost);

    final distByVehicle = <String, double>{};
    for (final v in vehicles) {
      distByVehicle[v.id] = 0;
    }
    for (final t in periodTrips) {
      distByVehicle[t.vehicleId] =
          (distByVehicle[t.vehicleId] ?? 0) + t.distanceKm;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Fleet Reports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'daily', label: Text('Daily')),
              ButtonSegment(value: 'weekly', label: Text('Weekly')),
              ButtonSegment(value: 'monthly', label: Text('Monthly')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              _kpi('Total Distance', '${totalDistance.toStringAsFixed(1)} km',
                  FleetTheme.greenMoving),
              const SizedBox(width: 10),
              _kpi(
                'Parking Time',
                formatDurationShort(Duration(seconds: totalParkedSec)),
                FleetTheme.blueParked,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _kpi('Expenses', '₹${totalExpCost.toStringAsFixed(0)}',
                  FleetTheme.navyDark),
              const SizedBox(width: 10),
              _kpi('Maintenance', '₹${totalMaintCost.toStringAsFixed(0)}',
                  FleetTheme.amberIdle),
            ],
          ),
          const SizedBox(height: 18),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Distance by Lorry (km)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 200,
                    child: vehicles.isEmpty
                        ? const Center(child: Text('No lorries'))
                        : BarChart(
                            BarChartData(
                              borderData: FlBorderData(show: false),
                              gridData: const FlGridData(show: true),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (val, _) {
                                      final idx = val.toInt();
                                      if (idx < 0 || idx >= vehicles.length) {
                                        return const SizedBox.shrink();
                                      }
                                      final reg = vehicles[idx].registrationNumber;
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          reg.length > 4
                                              ? reg.substring(reg.length - 4)
                                              : reg,
                                          style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              barGroups: List.generate(vehicles.length, (i) {
                                final d = distByVehicle[vehicles[i].id] ?? 0;
                                return BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: d,
                                      width: 22,
                                      color: FleetTheme.greenMoving,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ],
                                );
                              }),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Expense Breakdown',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  if (periodExpenses.isEmpty)
                    const Text('No expenses recorded in this period.',
                        style: TextStyle(color: FleetTheme.textMuted))
                  else
                    ...FleetExpense.categories.map((cat) {
                      final sum = periodExpenses
                          .where((e) => e.category == cat)
                          .fold<double>(0, (s, e) => s + e.amount);
                      if (sum <= 0) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(FleetExpense.labelForCategory(cat)),
                            Text('₹${sum.toStringAsFixed(0)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpi(String label, String value, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 12, color: FleetTheme.textMuted)),
              const SizedBox(height: 4),
              Text(value,
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
