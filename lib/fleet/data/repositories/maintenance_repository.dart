import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/config/fleet_config.dart';
import '../../domain/models/maintenance_record.dart';

class MaintenanceRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<MaintenanceRecord>> watchRecords({String? vehicleId}) {
    Query<Map<String, dynamic>> query = _db
        .collection(FleetConfig.colMaintenance)
        .orderBy('serviceDate', descending: true)
        .limit(100);

    if (vehicleId != null && vehicleId.isNotEmpty) {
      query = query.where('vehicleId', isEqualTo: vehicleId);
    }

    return query.snapshots().map((snap) => snap.docs
        .map((d) => MaintenanceRecord.fromMap(d.data(), id: d.id))
        .toList());
  }

  Future<void> addRecord(MaintenanceRecord record) async {
    await _db.collection(FleetConfig.colMaintenance).add({
      ...record.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markCompleted(String recordId) async {
    await _db
        .collection(FleetConfig.colMaintenance)
        .doc(recordId)
        .update({'status': 'completed'});
  }

  Future<void> deleteRecord(String recordId) async {
    await _db.collection(FleetConfig.colMaintenance).doc(recordId).delete();
  }
}
