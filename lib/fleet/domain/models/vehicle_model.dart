import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/config/fleet_config.dart';

enum VehicleStatus { moving, idle, parked, offline }

DateTime? _parseVehDate(dynamic v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  return null;
}

class VehicleLastLocation {
  final double latitude;
  final double longitude;
  final double speedKmh;
  final double accuracy;
  final double heading;
  final bool isMocked;
  final DateTime timestamp;

  const VehicleLastLocation({
    required this.latitude,
    required this.longitude,
    required this.speedKmh,
    required this.accuracy,
    this.heading = 0,
    this.isMocked = false,
    required this.timestamp,
  });

  bool get hasPoorAccuracy => accuracy > 50.0;

  factory VehicleLastLocation.fromMap(Map<String, dynamic> map) {
    return VehicleLastLocation(
      latitude: (map['latitude'] ?? 0).toDouble(),
      longitude: (map['longitude'] ?? 0).toDouble(),
      speedKmh: (map['speedKmh'] ?? 0).toDouble(),
      accuracy: (map['accuracy'] ?? 0).toDouble(),
      heading: (map['heading'] ?? 0).toDouble(),
      isMocked: map['isMocked'] ?? false,
      timestamp: _parseVehDate(map['timestamp']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'speedKmh': speedKmh,
      'accuracy': accuracy,
      'heading': heading,
      'isMocked': isMocked,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }
}

class VehicleModel {
  final String id;
  final String registrationNumber;
  final String model;
  final String make;
  final int year;
  final double capacityTons;
  final String fuelType;
  final String? currentDriverId;
  final String? currentDriverName;
  final String? currentDriverMobile;
  final String? activeTripId;
  final VehicleStatus rawStatus;
  final VehicleLastLocation? lastLocation;
  final double odometerKm;
  final double totalDistanceKm;
  final double overspeedLimitKmh;
  final String insuranceProvider;
  final String insurancePolicyNo;
  final DateTime? insuranceExpiry;
  final DateTime? fitnessExpiry;
  final DateTime? permitExpiry;
  final DateTime? parkedSince;
  final DateTime? lastUpdatedAt;

  const VehicleModel({
    required this.id,
    required this.registrationNumber,
    required this.model,
    this.make = '',
    this.year = 2022,
    this.capacityTons = 16.0,
    this.fuelType = 'Diesel',
    this.currentDriverId,
    this.currentDriverName,
    this.currentDriverMobile,
    this.activeTripId,
    this.rawStatus = VehicleStatus.offline,
    this.lastLocation,
    this.odometerKm = 0,
    this.totalDistanceKm = 0,
    this.overspeedLimitKmh = FleetConfig.defaultOverspeedLimitKmh,
    this.insuranceProvider = '',
    this.insurancePolicyNo = '',
    this.insuranceExpiry,
    this.fitnessExpiry,
    this.permitExpiry,
    this.parkedSince,
    this.lastUpdatedAt,
  });

  /// Computes effective real-time status accounting for stale GPS (>2 mins).
  VehicleStatus get effectiveStatus {
    if (lastLocation == null) return VehicleStatus.offline;
    final ageSec = DateTime.now().difference(lastLocation!.timestamp).inSeconds;
    if (activeTripId != null && ageSec > FleetConfig.offlineThresholdSec) {
      return VehicleStatus.offline;
    }
    if (ageSec > FleetConfig.offlineThresholdSec && rawStatus == VehicleStatus.moving) {
      return VehicleStatus.offline;
    }
    return rawStatus;
  }

  bool get isGpsStale {
    if (lastLocation == null) return true;
    return DateTime.now().difference(lastLocation!.timestamp).inSeconds >
        FleetConfig.offlineThresholdSec;
  }

  Duration get parkingDuration {
    if (effectiveStatus != VehicleStatus.parked && effectiveStatus != VehicleStatus.idle) {
      return Duration.zero;
    }
    final since = parkedSince ?? lastLocation?.timestamp;
    if (since == null) return Duration.zero;
    final diff = DateTime.now().difference(since);
    return diff.isNegative ? Duration.zero : diff;
  }

  double get currentSpeedKmh =>
      effectiveStatus == VehicleStatus.offline ? 0.0 : (lastLocation?.speedKmh ?? 0.0);

  factory VehicleModel.fromMap(Map<String, dynamic> map, {required String id}) {
    final statusStr = (map['status'] ?? 'offline').toString().toLowerCase();
    final parsedStatus = VehicleStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => VehicleStatus.offline,
    );
    final ins = map['insurance'] as Map<String, dynamic>?;

    return VehicleModel(
      id: id,
      registrationNumber: map['registrationNumber'] ?? '',
      model: map['model'] ?? '',
      make: map['make'] ?? '',
      year: (map['year'] ?? 2022) as int,
      capacityTons: (map['capacityTons'] ?? 16.0).toDouble(),
      fuelType: map['fuelType'] ?? 'Diesel',
      currentDriverId: map['currentDriverId'],
      currentDriverName: map['currentDriverName'],
      currentDriverMobile: map['currentDriverMobile'],
      activeTripId: map['activeTripId'],
      rawStatus: parsedStatus,
      lastLocation: map['lastLocation'] is Map<String, dynamic>
          ? VehicleLastLocation.fromMap(map['lastLocation'] as Map<String, dynamic>)
          : null,
      odometerKm: (map['odometerKm'] ?? 0).toDouble(),
      totalDistanceKm: (map['totalDistanceKm'] ?? 0).toDouble(),
      overspeedLimitKmh:
          (map['overspeedLimitKmh'] ?? FleetConfig.defaultOverspeedLimitKmh).toDouble(),
      insuranceProvider: ins?['provider'] ?? map['insuranceProvider'] ?? '',
      insurancePolicyNo: ins?['policyNumber'] ?? map['insurancePolicyNo'] ?? '',
      insuranceExpiry: _parseVehDate(ins?['expiryDate'] ?? map['insuranceExpiry']),
      fitnessExpiry: _parseVehDate(map['fitnessExpiry']),
      permitExpiry: _parseVehDate(map['permitExpiry']),
      parkedSince: _parseVehDate(map['parkedSince']),
      lastUpdatedAt: _parseVehDate(map['lastUpdatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'registrationNumber': registrationNumber,
      'model': model,
      'make': make,
      'year': year,
      'capacityTons': capacityTons,
      'fuelType': fuelType,
      'currentDriverId': currentDriverId,
      'currentDriverName': currentDriverName,
      'currentDriverMobile': currentDriverMobile,
      'activeTripId': activeTripId,
      'status': rawStatus.name,
      'lastLocation': lastLocation?.toMap(),
      'odometerKm': odometerKm,
      'totalDistanceKm': totalDistanceKm,
      'overspeedLimitKmh': overspeedLimitKmh,
      'insurance': {
        'provider': insuranceProvider,
        'policyNumber': insurancePolicyNo,
        'expiryDate': insuranceExpiry != null ? Timestamp.fromDate(insuranceExpiry!) : null,
      },
      'fitnessExpiry': fitnessExpiry != null ? Timestamp.fromDate(fitnessExpiry!) : null,
      'permitExpiry': permitExpiry != null ? Timestamp.fromDate(permitExpiry!) : null,
      'parkedSince': parkedSince != null ? Timestamp.fromDate(parkedSince!) : null,
      'lastUpdatedAt': lastUpdatedAt != null ? Timestamp.fromDate(lastUpdatedAt!) : null,
    };
  }
}
