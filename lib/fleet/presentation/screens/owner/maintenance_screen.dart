import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/maintenance_record.dart';
import '../../providers/fleet_providers.dart';

class MaintenanceScreen extends ConsumerStatefulWidget {
  final String? initialVehicleId;

  const MaintenanceScreen({super.key, this.initialVehicleId});

  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> {
  String? _filterVehicleId;

  @override
  void initState() {
    super.initState();
    _filterVehicleId = widget.initialVehicleId;
  }

  Future<void> _showAddMaintenanceDialog() async {
    final vehicles = ref.read(vehiclesStreamProvider).valueOrNull ?? const [];
    if (vehicles.isEmpty) return;

    var selectedVehicle = vehicles.firstWhere(
      (v) => v.id == _filterVehicleId,
      orElse: () => vehicles.first,
    );
    String type = 'general_service';
    String status = 'completed';
    final titleCtrl = TextEditingController();
    final costCtrl = TextEditingController();
    final workshopCtrl = TextEditingController();
    final mechanicCtrl = TextEditingController();
    final odoCtrl =
        TextEditingController(text: selectedVehicle.odometerKm.toStringAsFixed(0));
    DateTime? nextServiceDate;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Add Lorry Maintenance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedVehicle.id,
                  decoration: const InputDecoration(labelText: 'Lorry'),
                  items: vehicles
                      .map((v) => DropdownMenuItem(
                          value: v.id, child: Text(v.registrationNumber)))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    setDlg(() {
                      selectedVehicle =
                          vehicles.firstWhere((v) => v.id == id);
                    });
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Service Type'),
                  items: const [
                    DropdownMenuItem(
                        value: 'general_service',
                        child: Text('General Service')),
                    DropdownMenuItem(
                        value: 'oil_change', child: Text('Engine Oil Change')),
                    DropdownMenuItem(value: 'tyre', child: Text('Tyre Work')),
                    DropdownMenuItem(
                        value: 'brake', child: Text('Brake / Clutch')),
                    DropdownMenuItem(value: 'engine', child: Text('Engine')),
                    DropdownMenuItem(
                        value: 'insurance', child: Text('Insurance Renewal')),
                    DropdownMenuItem(
                        value: 'permit', child: Text('Permit / FC')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setDlg(() => type = v ?? 'general_service'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Work Summary (e.g. 2 Rear Tyres Replaced)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Cost (₹)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: odoCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Odometer (km)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: workshopCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Workshop / Garage'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: mechanicCtrl,
                  decoration: const InputDecoration(labelText: 'Mechanic Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(
                        value: 'completed', child: Text('Completed')),
                    DropdownMenuItem(
                        value: 'scheduled', child: Text('Scheduled')),
                    DropdownMenuItem(
                        value: 'in_progress', child: Text('In Workshop')),
                  ],
                  onChanged: (v) => setDlg(() => status = v ?? 'completed'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate:
                          DateTime.now().add(const Duration(days: 90)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 730)),
                    );
                    if (picked != null) {
                      setDlg(() => nextServiceDate = picked);
                    }
                  },
                  icon: const Icon(Icons.event),
                  label: Text(nextServiceDate == null
                      ? 'Set Next Service Due Date'
                      : 'Due: ${DateFormat('dd MMM yyyy').format(nextServiceDate!)}'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await ref.read(maintenanceRepositoryProvider).addRecord(
                      MaintenanceRecord(
                        id: '',
                        vehicleId: selectedVehicle.id,
                        vehicleRegNo: selectedVehicle.registrationNumber,
                        type: type,
                        title: titleCtrl.text.trim(),
                        cost: double.tryParse(costCtrl.text) ?? 0,
                        odometerAtService: double.tryParse(odoCtrl.text) ?? 0,
                        serviceDate: DateTime.now(),
                        nextServiceDate: nextServiceDate,
                        workshopName: workshopCtrl.text.trim(),
                        mechanicName: mechanicCtrl.text.trim(),
                        status: status,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Record'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = ref.watch(vehiclesStreamProvider).valueOrNull ?? const [];
    final recordsAsync = ref.watch(allMaintenanceStreamProvider);
    final fmt = DateFormat('dd MMM yyyy');

    return Scaffold(
      appBar: AppBar(title: const Text('Machan Lorry Maintenance')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: FleetTheme.navyDark,
        foregroundColor: FleetTheme.pureWhite,
        onPressed: _showAddMaintenanceDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Maintenance'),
      ),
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
            child: recordsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (records) {
                final filtered = _filterVehicleId == null
                    ? records
                    : records
                        .where((r) => r.vehicleId == _filterVehicleId)
                        .toList();
                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('No maintenance records yet.',
                        style: TextStyle(color: FleetTheme.textMuted)),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 84),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final r = filtered[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: r.status == 'completed'
                              ? FleetTheme.greenMoving.withValues(alpha: 0.15)
                              : FleetTheme.amberIdle.withValues(alpha: 0.15),
                          child: Icon(
                            Icons.build_rounded,
                            color: r.status == 'completed'
                                ? FleetTheme.greenMoving
                                : FleetTheme.amberIdle,
                          ),
                        ),
                        title: Text(
                          '${r.vehicleRegNo} • ${r.title}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r.type.replaceAll('_', ' ').toUpperCase()} • ${fmt.format(r.serviceDate)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            if (r.workshopName.isNotEmpty)
                              Text('Workshop: ${r.workshopName}',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: FleetTheme.textMuted)),
                            if (r.nextServiceDate != null)
                              Text(
                                'Next Due: ${fmt.format(r.nextServiceDate!)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: r.isDueSoon
                                      ? FleetTheme.redOffline
                                      : FleetTheme.textMuted,
                                ),
                              ),
                          ],
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('₹${r.cost.toStringAsFixed(0)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15)),
                            Text(r.status,
                                style: const TextStyle(
                                    fontSize: 10, color: FleetTheme.textMuted)),
                          ],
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
    final sel = _filterVehicleId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: sel,
        onSelected: (_) => setState(() => _filterVehicleId = id),
        selectedColor: FleetTheme.navyDark,
        labelStyle: TextStyle(
          color: sel ? FleetTheme.pureWhite : FleetTheme.textDark,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
