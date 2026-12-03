import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/vehicle_model.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/vehicle_card.dart';
import 'vehicle_details_screen.dart';

class VehicleListScreen extends ConsumerStatefulWidget {
  final void Function(String vehicleId) onTrackVehicle;

  const VehicleListScreen({super.key, required this.onTrackVehicle});

  @override
  ConsumerState<VehicleListScreen> createState() => _VehicleListScreenState();
}

class _VehicleListScreenState extends ConsumerState<VehicleListScreen> {
  String _query = '';
  VehicleStatus? _statusFilter;

  Future<void> _showAddLorryDialog() async {
    final regCtrl = TextEditingController();
    final modelCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '25');
    final odoCtrl = TextEditingController(text: '0');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add New Lorry'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: regCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                    labelText: 'Registration No (e.g. TN-09-GH-4004)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: modelCtrl,
                decoration:
                    const InputDecoration(labelText: 'Model (e.g. Tata Signa)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: capCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Capacity (Tons)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: odoCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Odometer (km)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (regCtrl.text.trim().isEmpty || modelCtrl.text.trim().isEmpty) {
                return;
              }
              await ref.read(fleetRepositoryProvider).addVehicle(
                    VehicleModel(
                      id: '',
                      registrationNumber: regCtrl.text.trim().toUpperCase(),
                      model: modelCtrl.text.trim(),
                      capacityTons: double.tryParse(capCtrl.text) ?? 20.0,
                      odometerKm: double.tryParse(odoCtrl.text) ?? 0.0,
                    ),
                  );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Add Lorry'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(vehiclesStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lorries'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Add Lorry',
            onPressed: _showAddLorryDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Search registration, model, or driver...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _filterChip('All', null),
                ...VehicleStatus.values.map(
                  (s) => _filterChip(
                    s.name[0].toUpperCase() + s.name.substring(1),
                    s,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: vehiclesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (vehicles) {
                final filtered = vehicles.where((v) {
                  final matchesQuery = _query.isEmpty ||
                      v.registrationNumber.toLowerCase().contains(_query) ||
                      v.model.toLowerCase().contains(_query) ||
                      (v.currentDriverName ?? '').toLowerCase().contains(_query);
                  final matchesStatus = _statusFilter == null ||
                      v.effectiveStatus == _statusFilter;
                  return matchesQuery && matchesStatus;
                }).toList();

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('No matching lorries found.',
                        style: TextStyle(color: FleetTheme.textMuted)),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final v = filtered[i];
                    return VehicleCard(
                      vehicle: v,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VehicleDetailsScreen(vehicleId: v.id),
                        ),
                      ),
                      onTrackMap: () => widget.onTrackVehicle(v.id),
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

  Widget _filterChip(String label, VehicleStatus? status) {
    final selected = _statusFilter == status;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _statusFilter = status),
        selectedColor: FleetTheme.navyDark,
        labelStyle: TextStyle(
          color: selected ? FleetTheme.pureWhite : FleetTheme.textDark,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
