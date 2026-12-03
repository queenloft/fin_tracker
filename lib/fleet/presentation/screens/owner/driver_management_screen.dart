import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/driver_model.dart';
import '../../providers/fleet_providers.dart';

class DriverManagementScreen extends ConsumerWidget {
  const DriverManagementScreen({super.key});

  Future<void> _showDriverForm(
      BuildContext context, WidgetRef ref, DriverModel? existing) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final mobileCtrl =
        TextEditingController(text: existing?.mobileNumber ?? '+91');
    final pinCtrl = TextEditingController(text: existing?.pinCode ?? '123456');
    final licenseCtrl =
        TextEditingController(text: existing?.licenseNumber ?? '');
    final emergencyCtrl =
        TextEditingController(text: existing?.emergencyContact ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Create Driver Account' : 'Edit Driver'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Driver Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Mobile Number'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Login PIN (min 6 chars)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: licenseCtrl,
                decoration: const InputDecoration(labelText: 'License Number'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emergencyCtrl,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'Emergency Contact'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty ||
                  mobileCtrl.text.trim().length < 10 ||
                  pinCtrl.text.trim().length < 6) {
                return;
              }
              final fleetRepo = ref.read(fleetRepositoryProvider);
              if (existing == null) {
                await fleetRepo.createDriver(
                  name: nameCtrl.text,
                  mobileNumber: mobileCtrl.text,
                  pinCode: pinCtrl.text,
                  licenseNumber: licenseCtrl.text,
                  emergencyContact: emergencyCtrl.text,
                  authRepo: ref.read(authRepositoryProvider),
                );
              } else {
                await fleetRepo.updateDriver(
                  DriverModel(
                    id: existing.id,
                    name: nameCtrl.text.trim(),
                    mobileNumber: mobileCtrl.text.trim(),
                    authEmail: existing.authEmail,
                    pinCode: pinCtrl.text.trim(),
                    authUid: existing.authUid,
                    licenseNumber: licenseCtrl.text.trim(),
                    licenseExpiry: existing.licenseExpiry,
                    emergencyContact: emergencyCtrl.text.trim(),
                    assignedVehicleId: existing.assignedVehicleId,
                    assignedVehicleRegNo: existing.assignedVehicleRegNo,
                    status: existing.status,
                    lastLoginAt: existing.lastLoginAt,
                    lastLoginDevice: existing.lastLoginDevice,
                    lastAuthMethod: existing.lastAuthMethod,
                    loginCount: existing.loginCount,
                    notes: existing.notes,
                  ),
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(existing == null ? 'Create' : 'Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAssignVehicleDialog(
      BuildContext context, WidgetRef ref, DriverModel driver) async {
    final vehicles = ref.read(vehiclesStreamProvider).valueOrNull ?? const [];
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Assign Lorry to ${driver.name}'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: vehicles
                .map((v) => ListTile(
                      leading: const Icon(Icons.local_shipping_rounded),
                      title: Text(v.registrationNumber),
                      subtitle: Text(
                          '${v.model} • Current: ${v.currentDriverName ?? 'Unassigned'}'),
                      trailing: v.id == driver.assignedVehicleId
                          ? const Icon(Icons.check_circle,
                              color: FleetTheme.greenMoving)
                          : null,
                      onTap: () async {
                        await ref
                            .read(fleetRepositoryProvider)
                            .assignDriverToVehicle(
                              vehicleId: v.id,
                              driverId: driver.id,
                            );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driversAsync = ref.watch(driversStreamProvider);
    final fmt = DateFormat('dd MMM, hh:mm a');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Drivers & Login Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: () => _showDriverForm(context, ref, null),
          ),
        ],
      ),
      body: driversAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (drivers) {
          if (drivers.isEmpty) {
            return const Center(child: Text('No drivers created yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: drivers.length,
            itemBuilder: (ctx, i) {
              final d = drivers[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: d.isActive
                                ? FleetTheme.navyDark
                                : FleetTheme.textMuted,
                            foregroundColor: FleetTheme.pureWhite,
                            child: Text(d.name.isNotEmpty ? d.name[0] : '?'),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(d.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16)),
                                Text(d.mobileNumber,
                                    style: const TextStyle(
                                        color: FleetTheme.textMuted,
                                        fontSize: 13)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: (d.isActive
                                      ? FleetTheme.greenMoving
                                      : FleetTheme.redOffline)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              d.isActive ? 'Active' : 'Inactive',
                              style: TextStyle(
                                color: d.isActive
                                    ? FleetTheme.greenMoving
                                    : FleetTheme.redOffline,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: FleetTheme.offWhite,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Assigned Lorry: ${d.assignedVehicleRegNo ?? 'Unassigned'}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Login PIN: ${d.pinCode.isNotEmpty ? d.pinCode : 'OTP Only'} • Logins: ${d.loginCount}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            Text(
                              'Last Login: ${d.lastLoginAt != null ? fmt.format(d.lastLoginAt!) : 'Never'}'
                              '${d.lastAuthMethod.isNotEmpty ? ' (${d.lastAuthMethod.toUpperCase()})' : ''}',
                              style: const TextStyle(
                                  fontSize: 11, color: FleetTheme.textMuted),
                            ),
                            if (d.lastLoginDevice.isNotEmpty)
                              Text(
                                'Device: ${d.lastLoginDevice}',
                                style: const TextStyle(
                                    fontSize: 11, color: FleetTheme.textMuted),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final uri =
                                  Uri(scheme: 'tel', path: d.mobileNumber);
                              if (await canLaunchUrl(uri)) await launchUrl(uri);
                            },
                            icon: const Icon(Icons.call, size: 15),
                            label: const Text('Call'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showAssignVehicleDialog(context, ref, d),
                            icon: const Icon(Icons.local_shipping, size: 15),
                            label: const Text('Assign Lorry'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showDriverForm(context, ref, d),
                            icon: const Icon(Icons.edit, size: 15),
                            label: const Text('Edit'),
                          ),
                          TextButton(
                            onPressed: () => ref
                                .read(fleetRepositoryProvider)
                                .toggleDriverStatus(d, !d.isActive),
                            child: Text(
                              d.isActive ? 'Deactivate' : 'Activate',
                              style: TextStyle(
                                color: d.isActive
                                    ? FleetTheme.redOffline
                                    : FleetTheme.greenMoving,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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
