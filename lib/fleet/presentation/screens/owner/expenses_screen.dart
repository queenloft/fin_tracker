import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/fleet_expense.dart';
import '../../providers/fleet_providers.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  final String? initialVehicleId;

  const ExpensesScreen({super.key, this.initialVehicleId});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  String? _filterVehicleId;

  @override
  void initState() {
    super.initState();
    _filterVehicleId = widget.initialVehicleId;
  }

  Future<void> _showAddExpenseDialog() async {
    final vehicles = ref.read(vehiclesStreamProvider).valueOrNull ?? const [];
    if (vehicles.isEmpty) return;

    var selectedVehicle = vehicles.firstWhere(
      (v) => v.id == _filterVehicleId,
      orElse: () => vehicles.first,
    );
    String category = 'fuel';
    String paymentMode = 'upi';
    final amountCtrl = TextEditingController();
    final litersCtrl = TextEditingController();
    final odoCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Add Lorry Expense'),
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
                    setDlg(() =>
                        selectedVehicle = vehicles.firstWhere((v) => v.id == id));
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: FleetExpense.categories
                      .map((c) => DropdownMenuItem(
                          value: c, child: Text(FleetExpense.labelForCategory(c))))
                      .toList(),
                  onChanged: (v) => setDlg(() => category = v ?? 'fuel'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount (₹)'),
                ),
                if (category == 'fuel') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: litersCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Diesel Liters (optional)'),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: odoCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Odometer km (optional)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: paymentMode,
                  decoration: const InputDecoration(labelText: 'Payment Mode'),
                  items: const [
                    DropdownMenuItem(value: 'upi', child: Text('UPI')),
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'card', child: Text('Fuel Card')),
                    DropdownMenuItem(value: 'credit', child: Text('Bunk Credit')),
                  ],
                  onChanged: (v) => setDlg(() => paymentMode = v ?? 'upi'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Notes (Bunk / Toll / Reason)'),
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
                final amt = double.tryParse(amountCtrl.text) ?? 0;
                if (amt <= 0) return;
                await ref.read(expenseRepositoryProvider).addExpense(
                      FleetExpense(
                        id: '',
                        vehicleId: selectedVehicle.id,
                        vehicleRegNo: selectedVehicle.registrationNumber,
                        driverId: selectedVehicle.currentDriverId,
                        driverName: selectedVehicle.currentDriverName,
                        category: category,
                        amount: amt,
                        quantityLiters: double.tryParse(litersCtrl.text),
                        odometerKm: double.tryParse(odoCtrl.text),
                        description: descCtrl.text.trim(),
                        paymentMode: paymentMode,
                        expenseDate: DateTime.now(),
                        createdByRole: 'owner',
                        createdByName: 'Machan',
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Expense'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = ref.watch(vehiclesStreamProvider).valueOrNull ?? const [];
    final expensesAsync = ref.watch(allExpensesStreamProvider);
    final fmt = DateFormat('dd MMM yyyy');

    return Scaffold(
      appBar: AppBar(title: const Text('Lorry Expense Tracking')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: FleetTheme.greenMoving,
        foregroundColor: FleetTheme.navyDark,
        onPressed: _showAddExpenseDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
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
            child: expensesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (expenses) {
                final filtered = _filterVehicleId == null
                    ? expenses
                    : expenses
                        .where((e) => e.vehicleId == _filterVehicleId)
                        .toList();
                final total =
                    filtered.fold<double>(0, (s, e) => s + e.amount);

                return Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: FleetTheme.navyDark,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Filtered Spend',
                              style: TextStyle(color: Colors.white70)),
                          Text(
                            '₹${total.toStringAsFixed(0)}',
                            style: const TextStyle(
                              color: FleetTheme.greenMoving,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text('No expenses recorded yet.',
                                  style:
                                      TextStyle(color: FleetTheme.textMuted)),
                            )
                          : ListView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 8, 16, 84),
                              itemCount: filtered.length,
                              itemBuilder: (ctx, i) {
                                final e = filtered[i];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor:
                                          FleetTheme.navyDark.withValues(alpha: 0.1),
                                      child: Icon(
                                        e.category == 'fuel'
                                            ? Icons.local_gas_station_rounded
                                            : Icons.receipt_long_rounded,
                                        color: FleetTheme.navyDark,
                                      ),
                                    ),
                                    title: Text(
                                      '${e.vehicleRegNo} • ${FleetExpense.labelForCategory(e.category)}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                    subtitle: Text(
                                      '${fmt.format(e.expenseDate)} • ${e.paymentMode.toUpperCase()}'
                                      '${e.quantityLiters != null ? ' • ${e.quantityLiters}L' : ''}'
                                      '${e.description.isNotEmpty ? '\n${e.description}' : ''}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: Text(
                                      '₹${e.amount.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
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
