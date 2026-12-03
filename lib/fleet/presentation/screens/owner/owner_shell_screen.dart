import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/fleet_theme.dart';
import '../../providers/fleet_providers.dart';
import 'alerts_screen.dart';
import 'driver_management_screen.dart';
import 'expenses_screen.dart';
import 'live_map_screen.dart';
import 'maintenance_screen.dart';
import 'owner_dashboard_screen.dart';
import 'owner_settings_screen.dart';
import 'reports_screen.dart';
import 'trip_history_screen.dart';
import 'vehicle_list_screen.dart';

class OwnerShellScreen extends ConsumerStatefulWidget {
  const OwnerShellScreen({super.key});

  @override
  ConsumerState<OwnerShellScreen> createState() => _OwnerShellScreenState();
}

class _OwnerShellScreenState extends ConsumerState<OwnerShellScreen> {
  int _tabIndex = 0;
  String? _focusVehicleIdOnMap;

  void _openMapForVehicle(String vehicleId) {
    setState(() {
      _focusVehicleIdOnMap = vehicleId;
      _tabIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final unreadAlerts = ref.watch(unreadAlertCountProvider);

    final pages = [
      OwnerDashboardScreen(
        onOpenLiveMap: () => setState(() => _tabIndex = 1),
        onOpenVehicleMap: _openMapForVehicle,
        onOpenTab: (idx) => setState(() => _tabIndex = idx),
      ),
      LiveFleetMapScreen(focusVehicleId: _focusVehicleIdOnMap),
      VehicleListScreen(onTrackVehicle: _openMapForVehicle),
      const TripHistoryScreen(),
      const _OwnerManageHubScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _tabIndex, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        onTap: (i) => setState(() => _tabIndex = i),
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_rounded),
            label: 'Dashboard',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.map_rounded),
            label: 'Live Map',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.local_shipping_rounded),
            label: 'Lorries',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.route_rounded),
            label: 'Trips',
          ),
          BottomNavigationBarItem(
            icon: Badge(
              isLabelVisible: unreadAlerts > 0,
              label: Text('$unreadAlerts'),
              backgroundColor: FleetTheme.redOffline,
              child: const Icon(Icons.grid_view_rounded),
            ),
            label: 'Manage',
          ),
        ],
      ),
    );
  }
}

class _OwnerManageHubScreen extends ConsumerWidget {
  const _OwnerManageHubScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadAlertCountProvider);
    final items = [
      _HubItem(
        title: 'Lorry Maintenance',
        subtitle: 'Service, oil, tyres, insurance & repairs',
        icon: Icons.build_circle_rounded,
        color: FleetTheme.amberIdle,
        page: const MaintenanceScreen(),
      ),
      _HubItem(
        title: 'Fleet Expenses',
        subtitle: 'Diesel, toll, driver bata & running cost',
        icon: Icons.account_balance_wallet_rounded,
        color: FleetTheme.greenMoving,
        page: const ExpensesScreen(),
      ),
      _HubItem(
        title: 'Drivers & Logins',
        subtitle: 'Manage drivers, assignments & login PINs',
        icon: Icons.people_alt_rounded,
        color: FleetTheme.blueParked,
        page: const DriverManagementScreen(),
      ),
      _HubItem(
        title: 'Distance & Cost Reports',
        subtitle: 'Daily, weekly & monthly fleet analytics',
        icon: Icons.bar_chart_rounded,
        color: FleetTheme.navyLight,
        page: const ReportsScreen(),
      ),
      _HubItem(
        title: 'Alerts & Notifications',
        subtitle: unread > 0
            ? '$unread unread alerts (overspeed / offline)'
            : 'All fleet alerts acknowledged',
        icon: Icons.notifications_active_rounded,
        color: FleetTheme.redOffline,
        badgeCount: unread,
        page: const AlertsScreen(),
      ),
      _HubItem(
        title: 'Settings & Login Audit',
        subtitle: 'All login logs, overspeed limits & app switch',
        icon: Icons.settings_rounded,
        color: FleetTheme.navyDark,
        page: const OwnerSettingsScreen(),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Fleet Management')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = items[index];
          return Card(
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: item.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(item.icon, color: item.color),
              ),
              title: Text(
                item.title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                item.subtitle,
                style: const TextStyle(fontSize: 12, color: FleetTheme.textMuted),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (item.badgeCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: FleetTheme.redOffline,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${item.badgeCount}',
                        style: const TextStyle(
                            color: FleetTheme.pureWhite,
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => item.page),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HubItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Widget page;
  final int badgeCount;

  const _HubItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.page,
    this.badgeCount = 0,
  });
}
