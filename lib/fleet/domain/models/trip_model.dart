import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _parseTripDate(dynamic v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  return null;
}

class TripStop {
  final double latitude;
  final double longitude;
  final DateTime startTime;
  final DateTime? endTime;
  final int durationSec;

  const TripStop({
    required this.latitude,
    required this.longitude,
    required this.startTime,
    this.endTime,
    this.durationSec = 0,
  });

  factory TripStop.fromMap(Map<String, dynamic> map) {
    return TripStop(
      latitude: (map['latitude'] ?? 0).toDouble(),
      longitude: (map['longitude'] ?? 0).toDouble(),
      startTime: _parseTripDate(map['startTime']) ?? DateTime.now(),
      endTime: _parseTripDate(map['endTime']),
      durationSec: (map['durationSec'] ?? 0) as int,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'startTime': Timestamp.fromDate(startTime),
      'endTime': endTime != null ? Timestamp.fromDate(endTime!) : null,
      'durationSec': durationSec,
    };
  }
}

class TripModel {
  final String id;
  final String vehicleId;
  final String vehicleRegNo;
  final String driverId;
  final String driverName;
  final String driverMobile;
  final String status; // 'active' | 'completed'
  final DateTime startTime;
  final DateTime? endTime;
  final double? startLat;
  final double? startLng;
  final double? endLat;
  final double? endLng;
  final double distanceKm;
  final double maxSpeedKmh;
  final double avgSpeedKmh;
  final int idleDurationSec;
  final int parkedDurationSec;
  final int stopCount;
  final List<TripStop> stops;
  final String notes;

  const TripModel({
    required this.id,
    required this.vehicleId,
    required this.vehicleRegNo,
    required this.driverId,
    required this.driverName,
    this.driverMobile = '',
    this.status = 'active',
    required this.startTime,
    this.endTime,
    this.startLat,
    this.startLng,
    this.endLat,
    this.endLng,
    this.distanceKm = 0,
    this.maxSpeedKmh = 0,
    this.avgSpeedKmh = 0,
    this.idleDurationSec = 0,
    this.parkedDurationSec = 0,
    this.stopCount = 0,
    this.stops = const [],
    this.notes = '',
  });

  bool get isActive => status == 'active';

  Duration get duration {
    final end = endTime ?? DateTime.now();
    final d = end.difference(startTime);
    return d.isNegative ? Duration.zero : d;
  }

  factory TripModel.fromMap(Map<String, dynamic> map, {required String id}) {
    final rawStops = map['stops'] as List<dynamic>? ?? const [];
    return TripModel(
      id: id,
      vehicleId: map['vehicleId'] ?? '',
      vehicleRegNo: map['vehicleRegNo'] ?? '',
      driverId: map['driverId'] ?? '',
      driverName: map['driverName'] ?? '',
      driverMobile: map['driverMobile'] ?? '',
      status: map['status'] ?? 'active',
      startTime: _parseTripDate(map['startTime']) ?? DateTime.now(),
      endTime: _parseTripDate(map['endTime']),
      startLat: (map['startLat'] as num?)?.toDouble(),
      startLng: (map['startLng'] as num?)?.toDouble(),
      endLat: (map['endLat'] as num?)?.toDouble(),
      endLng: (map['endLng'] as num?)?.toDouble(),
      distanceKm: (map['distanceKm'] ?? 0).toDouble(),
      maxSpeedKmh: (map['maxSpeedKmh'] ?? 0).toDouble(),
      avgSpeedKmh: (map['avgSpeedKmh'] ?? 0).toDouble(),
      idleDurationSec: (map['idleDurationSec'] ?? 0) as int,
      parkedDurationSec: (map['parkedDurationSec'] ?? 0) as int,
      stopCount: (map['stopCount'] ?? rawStops.length) as int,
      stops: rawStops
          .whereType<Map<String, dynamic>>()
          .map(TripStop.fromMap)
          .toList(),
      notes: map['notes'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'vehicleId': vehicleId,
      'vehicleRegNo': vehicleRegNo,
      'driverId': driverId,
      'driverName': driverName,
      'driverMobile': driverMobile,
      'status': status,
      'startTime': Timestamp.fromDate(startTime),
      'endTime': endTime != null ? Timestamp.fromDate(endTime!) : null,
      'startLat': startLat,
      'startLng': startLng,
      'endLat': endLat,
      'endLng': endLng,
      'distanceKm': distanceKm,
      'maxSpeedKmh': maxSpeedKmh,
      'avgSpeedKmh': avgSpeedKmh,
      'idleDurationSec': idleDurationSec,
      'parkedDurationSec': parkedDurationSec,
      'stopCount': stopCount,
      'stops': stops.map((s) => s.toMap()).toList(),
      'notes': notes,
    };
  }
}
