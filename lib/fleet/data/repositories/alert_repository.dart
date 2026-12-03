import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/config/fleet_config.dart';
import '../../domain/models/fleet_alert.dart';

class AlertRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<FleetAlert>> watchAlerts({int limit = 100}) {
    return _db
        .collection(FleetConfig.colAlerts)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => FleetAlert.fromMap(d.data(), id: d.id)).toList());
  }

  Future<void> markAsRead(String alertId) async {
    await _db
        .collection(FleetConfig.colAlerts)
        .doc(alertId)
        .update({'isRead': true});
  }

  Future<void> markAllRead() async {
    final unread = await _db
        .collection(FleetConfig.colAlerts)
        .where('isRead', isEqualTo: false)
        .limit(100)
        .get();
    if (unread.docs.isEmpty) return;
    final batch = _db.batch();
    for (final doc in unread.docs) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }
}
