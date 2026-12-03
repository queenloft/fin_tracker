import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/fleet_user.dart';
import '../../providers/fleet_providers.dart';

class DriverProfileScreen extends ConsumerStatefulWidget {
  final FleetUser fleetUser;

  const DriverProfileScreen({super.key, required this.fleetUser});

  @override
  ConsumerState<DriverProfileScreen> createState() =>
      _DriverProfileScreenState();
}

class _DriverProfileScreenState extends ConsumerState<DriverProfileScreen> {
  PermissionStatus? _locFg;
  PermissionStatus? _locBg;
  PermissionStatus? _notif;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    final fg = await Permission.locationWhenInUse.status;
    final bg = await Permission.locationAlways.status;
    final n = await Permission.notification.status;
    if (mounted) {
      setState(() {
        _locFg = fg;
        _locBg = bg;
        _notif = n;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.fleetUser;
    final fmt = DateFormat('dd MMM yyyy, hh:mm a');

    return Scaffold(
      appBar: AppBar(title: const Text('Driver Profile')),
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
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: FleetTheme.navyDark,
                        foregroundColor: FleetTheme.pureWhite,
                        child: Text(
                          u.name.isNotEmpty ? u.name[0].toUpperCase() : 'D',
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u.name,
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w800)),
                            Text(u.mobileNumber,
                                style: const TextStyle(
                                    color: FleetTheme.textMuted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  _kv('Role', 'Driver (Assigned Lorry Only)'),
                  _kv('Assigned Vehicle ID', u.assignedVehicleId ?? 'None'),
                  _kv('Auth Method', u.lastAuthMethod.toUpperCase()),
                  _kv(
                    'Last Login',
                    u.lastLoginAt != null ? fmt.format(u.lastLoginAt!) : 'Now',
                  ),
                  _kv('Total Logins', '${u.loginCount}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tracking Permissions',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 10),
                  _permRow('Location (While In Use)', _locFg),
                  _permRow('Background Location (Always)', _locBg),
                  _permRow('Tracking Notification', _notif),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await openAppSettings();
                      await _checkPermissions();
                    },
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Open App Location Settings'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: FleetTheme.redOffline,
              foregroundColor: FleetTheme.pureWhite,
            ),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(color: FleetTheme.textMuted)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _permRow(String label, PermissionStatus? status) {
    final granted = status?.isGranted ?? false;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            granted ? 'Granted' : 'Needs Action',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: granted ? FleetTheme.greenMoving : FleetTheme.amberIdle,
            ),
          ),
        ],
      ),
    );
  }
}
