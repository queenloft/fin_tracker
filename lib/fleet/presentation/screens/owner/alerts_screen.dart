import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../providers/fleet_providers.dart';

class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  Color _colorForSeverity(String sev) {
    switch (sev) {
      case 'critical':
        return FleetTheme.redOffline;
      case 'warning':
        return FleetTheme.amberIdle;
      default:
        return FleetTheme.greenMoving;
    }
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'overspeed':
        return Icons.speed_rounded;
      case 'gps_offline':
        return Icons.gps_off_rounded;
      case 'maintenance_due':
      case 'insurance_expiry':
        return Icons.build_circle_outlined;
      default:
        return Icons.notifications_active_outlined;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertsAsync = ref.watch(alertsStreamProvider);
    final fmt = DateFormat('dd MMM, hh:mm a');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fleet Alerts'),
        actions: [
          TextButton(
            onPressed: () => ref.read(alertRepositoryProvider).markAllRead(),
            child: const Text(
              'Mark All Read',
              style: TextStyle(color: FleetTheme.greenMoving),
            ),
          ),
        ],
      ),
      body: alertsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (alerts) {
          if (alerts.isEmpty) {
            return const Center(
              child: Text('No fleet alerts right now.',
                  style: TextStyle(color: FleetTheme.textMuted)),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: alerts.length,
            itemBuilder: (ctx, i) {
              final a = alerts[i];
              final color = _colorForSeverity(a.severity);
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                color: a.isRead
                    ? FleetTheme.pureWhite
                    : color.withValues(alpha: 0.06),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.15),
                    child: Icon(_iconForType(a.type), color: color),
                  ),
                  title: Text(
                    a.vehicleRegNo,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.message),
                      const SizedBox(height: 4),
                      Text(
                        fmt.format(a.createdAt),
                        style: const TextStyle(
                            fontSize: 11, color: FleetTheme.textMuted),
                      ),
                    ],
                  ),
                  trailing: a.isRead
                      ? const Icon(Icons.done_all,
                          size: 18, color: FleetTheme.textMuted)
                      : IconButton(
                          icon: const Icon(Icons.check_circle_outline,
                              color: FleetTheme.greenMoving),
                          onPressed: () => ref
                              .read(alertRepositoryProvider)
                              .markAsRead(a.id),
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
