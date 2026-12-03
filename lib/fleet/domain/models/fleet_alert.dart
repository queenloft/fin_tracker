import 'package:cloud_firestore/cloud_firestore.dart';

class FleetAlert {
  final String id;
  final String type; // overspeed | gps_offline | maintenance_due | insurance_expiry | trip_start | trip_end | low_accuracy
  final String severity; // info | warning | critical
  final String vehicleId;
  final String vehicleRegNo;
  final String? driverId;
  final String? driverName;
  final String? tripId;
  final String message;
  final bool isRead;
  final DateTime createdAt;

  const FleetAlert({
    required this.id,
    required this.type,
    required this.severity,
    required this.vehicleId,
    required this.vehicleRegNo,
    this.driverId,
    this.driverName,
    this.tripId,
    required this.message,
    this.isRead = false,
    required this.createdAt,
  });

  factory FleetAlert.fromMap(Map<String, dynamic> map, {required String id}) {
    final ts = map['createdAt'];
    DateTime created = DateTime.now();
    if (ts is Timestamp) created = ts.toDate();
    if (ts is String) created = DateTime.tryParse(ts) ?? created;

    return FleetAlert(
      id: id,
      type: map['type'] ?? 'info',
      severity: map['severity'] ?? 'info',
      vehicleId: map['vehicleId'] ?? '',
      vehicleRegNo: map['vehicleRegNo'] ?? '',
      driverId: map['driverId'],
      driverName: map['driverName'],
      tripId: map['tripId'],
      message: map['message'] ?? '',
      isRead: map['isRead'] ?? false,
      createdAt: created,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'type': type,
      'severity': severity,
      'vehicleId': vehicleId,
      'vehicleRegNo': vehicleRegNo,
      'driverId': driverId,
      'driverName': driverName,
      'tripId': tripId,
      'message': message,
      'isRead': isRead,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
