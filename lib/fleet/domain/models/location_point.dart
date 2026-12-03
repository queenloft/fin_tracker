import 'package:cloud_firestore/cloud_firestore.dart';

class LocationPoint {
  final int? localId;
  final String vehicleId;
  final String tripId;
  final String driverId;
  final double latitude;
  final double longitude;
  final double speedKmh;
  final double accuracy;
  final double heading;
  final bool isMocked;
  final String statusAtPoint; // 'moving' | 'idle' | 'parked'
  final DateTime recordedAt;

  const LocationPoint({
    this.localId,
    required this.vehicleId,
    required this.tripId,
    required this.driverId,
    required this.latitude,
    required this.longitude,
    required this.speedKmh,
    required this.accuracy,
    this.heading = 0,
    this.isMocked = false,
    required this.statusAtPoint,
    required this.recordedAt,
  });

  String get firestoreDocId => '${tripId}_${recordedAt.millisecondsSinceEpoch}';

  bool get isAccurateForDistance => accuracy <= 40.0 && !isMocked;

  factory LocationPoint.fromFirestore(Map<String, dynamic> map) {
    final ts = map['recordedAt'];
    DateTime recorded;
    if (ts is Timestamp) {
      recorded = ts.toDate();
    } else if (ts is int) {
      recorded = DateTime.fromMillisecondsSinceEpoch(ts);
    } else {
      recorded = DateTime.tryParse(ts?.toString() ?? '') ?? DateTime.now();
    }

    return LocationPoint(
      vehicleId: map['vehicleId'] ?? '',
      tripId: map['tripId'] ?? '',
      driverId: map['driverId'] ?? '',
      latitude: (map['latitude'] ?? 0).toDouble(),
      longitude: (map['longitude'] ?? 0).toDouble(),
      speedKmh: (map['speedKmh'] ?? 0).toDouble(),
      accuracy: (map['accuracy'] ?? 0).toDouble(),
      heading: (map['heading'] ?? 0).toDouble(),
      isMocked: map['isMocked'] ?? false,
      statusAtPoint: map['statusAtPoint'] ?? 'idle',
      recordedAt: recorded,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'vehicleId': vehicleId,
      'tripId': tripId,
      'driverId': driverId,
      'latitude': latitude,
      'longitude': longitude,
      'speedKmh': speedKmh,
      'accuracy': accuracy,
      'heading': heading,
      'isMocked': isMocked,
      'statusAtPoint': statusAtPoint,
      'recordedAt': Timestamp.fromDate(recordedAt),
      'uploadedAt': FieldValue.serverTimestamp(),
    };
  }

  factory LocationPoint.fromSqlite(Map<String, dynamic> map) {
    return LocationPoint(
      localId: map['id'] as int?,
      vehicleId: map['vehicle_id'] as String,
      tripId: map['trip_id'] as String,
      driverId: map['driver_id'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      speedKmh: (map['speed_kmh'] as num).toDouble(),
      accuracy: (map['accuracy'] as num).toDouble(),
      heading: (map['heading'] as num).toDouble(),
      isMocked: (map['is_mocked'] as int) == 1,
      statusAtPoint: map['status_at_point'] as String,
      recordedAt: DateTime.fromMillisecondsSinceEpoch(map['recorded_at_ms'] as int),
    );
  }

  Map<String, dynamic> toSqlite() {
    return {
      'vehicle_id': vehicleId,
      'trip_id': tripId,
      'driver_id': driverId,
      'latitude': latitude,
      'longitude': longitude,
      'speed_kmh': speedKmh,
      'accuracy': accuracy,
      'heading': heading,
      'is_mocked': isMocked ? 1 : 0,
      'status_at_point': statusAtPoint,
      'recorded_at_ms': recordedAt.millisecondsSinceEpoch,
    };
  }
}
