import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/config/fleet_config.dart';
import '../../domain/models/fleet_expense.dart';

class ExpenseRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<FleetExpense>> watchExpenses({String? vehicleId, String? tripId}) {
    Query<Map<String, dynamic>> query = _db
        .collection(FleetConfig.colExpenses)
        .orderBy('expenseDate', descending: true)
        .limit(150);

    if (tripId != null && tripId.isNotEmpty) {
      query = query.where('tripId', isEqualTo: tripId);
    } else if (vehicleId != null && vehicleId.isNotEmpty) {
      query = query.where('vehicleId', isEqualTo: vehicleId);
    }

    return query.snapshots().map((snap) =>
        snap.docs.map((d) => FleetExpense.fromMap(d.data(), id: d.id)).toList());
  }

  Future<void> addExpense(FleetExpense expense) async {
    await _db.collection(FleetConfig.colExpenses).add({
      ...expense.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteExpense(String expenseId) async {
    await _db.collection(FleetConfig.colExpenses).doc(expenseId).delete();
  }
}
