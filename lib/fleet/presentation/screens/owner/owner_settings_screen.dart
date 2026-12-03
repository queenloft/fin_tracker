import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart' as legacy_provider;
import '../../../../providers/analytics_provider.dart';
import '../../../../providers/settings_provider.dart';
import '../../../../providers/transaction_provider.dart';
import '../../../../ui/screens/dashboard_screen.dart' as fin_tracker;
import '../../../app/fleet_theme.dart';
import '../../providers/fleet_providers.dart';

class OwnerSettingsScreen extends ConsumerWidget {
  const OwnerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentFleetUserProvider).valueOrNull;
    final vehicles = ref.watch(vehiclesStreamProvider).valueOrNull ?? const [];
    final loginLogsAsync = ref.watch(loginAuditLogsProvider);
    final fmt = DateFormat('dd MMM, hh:mm:ss a');

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Login Audit')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (user != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CURRENT OWNER SESSION',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: FleetTheme.greenMoving,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(user.name,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    Text('Email: ${user.email}'),
                    Text('Role: ${user.role.toUpperCase()} • UID: ${user.uid}'),
                    Text(
                      'Last Login: ${user.lastLoginAt != null ? fmt.format(user.lastLoginAt!) : 'Active'} • Total Logins: ${user.loginCount}',
                      style: const TextStyle(
                          fontSize: 12, color: FleetTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),

          // Overspeed Thresholds per Lorry
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Overspeed Limits (km/h)',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 8),
                  ...vehicles.map((v) => Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(v.registrationNumber,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () => ref
                                    .read(fleetRepositoryProvider)
                                    .updateOverspeedLimit(
                                        v.id, (v.overspeedLimitKmh - 5).clamp(40, 120)),
                              ),
                              Text(v.overspeedLimitKmh.toStringAsFixed(0),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: () => ref
                                    .read(fleetRepositoryProvider)
                                    .updateOverspeedLimit(
                                        v.id, (v.overspeedLimitKmh + 5).clamp(40, 120)),
                              ),
                            ],
                          ),
                        ],
                      )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // All Login Audit Logs (for Machan to inspect every login attempt & detail)
          const Text(
            'All Login Details & Access Audit',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          loginLogsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Error loading login logs: $e'),
            data: (logs) {
              if (logs.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No login audit records yet.'),
                  ),
                );
              }
              return Column(
                children: logs.take(25).map((l) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Icon(
                        l.success ? Icons.verified_user : Icons.gpp_bad,
                        color: l.success
                            ? FleetTheme.greenMoving
                            : FleetTheme.redOffline,
                      ),
                      title: Text(
                        '${l.name} (${l.role.toUpperCase()})',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      subtitle: Text(
                        '${l.identifier} • ${l.authMethod.toUpperCase()}\n'
                        '${fmt.format(l.timestamp)}'
                        '${l.vehicleRegNo != null ? ' • Lorry: ${l.vehicleRegNo}' : ''}'
                        '${l.deviceInfo.isNotEmpty ? '\n${l.deviceInfo}' : ''}'
                        '${!l.success && l.failureReason.isNotEmpty ? '\nError: ${l.failureReason}' : ''}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 14),

          OutlinedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => legacy_provider.MultiProvider(
                    providers: [
                      legacy_provider.ChangeNotifierProvider(
                        create: (_) => SettingsProvider()..initialize(),
                      ),
                      legacy_provider.ChangeNotifierProvider(
                        create: (_) => TransactionProvider()..initialize(),
                      ),
                      legacy_provider.ChangeNotifierProvider(
                        create: (_) => AnalyticsProvider(),
                      ),
                    ],
                    child: const fin_tracker.DashboardScreen(),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: const Text('Open Personal Finance Tracker'),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: FleetTheme.redOffline,
              foregroundColor: FleetTheme.pureWhite,
            ),
            onPressed: () async {
              await ref.read(authRepositoryProvider).signOut();
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}
