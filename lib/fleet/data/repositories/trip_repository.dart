import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/config/fleet_config.dart';
import '../../domain/models/location_point.dart';
import '../../domain/models/trip_model.dart';

class TripRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<TripModel>> watchTrips({String? vehicleId, String? driverId, int limit = 60}) {
    Query<Map<String, dynamic>> query = _db
        .collection(FleetConfig.colTrips)
        .orderBy('startTime', descending: true)
        .limit(limit);

    if (vehicleId != null && vehicleId.isNotEmpty) {
      query = query.where('vehicleId', isEqualTo: vehicleId);
    } else if (driverId != null && driverId.isNotEmpty) {
      query = query.where('driverId', isEqualTo: driverId);
    }

    return query.snapshots().map((snap) =>
        snap.docs.map((d) => TripModel.fromMap(d.data(), id: d.id)).toList());
  }

  Stream<TripModel?> watchActiveTripForVehicle(
    String vehicleId, {
    String? driverId,
  }) {
    Query<Map<String, dynamic>> query = _db
        .collection(FleetConfig.colTrips)
        .where('vehicleId', isEqualTo: vehicleId)
        .where('status', isEqualTo: 'active');
    if (driverId != null && driverId.isNotEmpty) {
      query = query.where('driverId', isEqualTo: driverId);
    }
    return query.limit(1).snapshots().map((snap) => snap.docs.isEmpty
        ? null
        : TripModel.fromMap(snap.docs.first.data(), id: snap.docs.first.id));
  }

  /// Starts a trip only if:
  /// 1. Driver is currently assigned to [vehicleId]
  /// 2. Vehicle has NO active trip
  Future<TripModel> startTrip({
    required String vehicleId,
    required String driverId,
    double? startLat,
    double? startLng,
    String notes = '',
  }) async {
    final tripRef = _db.collection(FleetConfig.colTrips).doc();
    final now = DateTime.now();

    late TripModel createdTrip;

    await _db.runTransaction((tx) async {
      final vehicleRef = _db.collection(FleetConfig.colVehicles).doc(vehicleId);
      final driverRef = _db.collection(FleetConfig.colDrivers).doc(driverId);

      final vSnap = await tx.get(vehicleRef);
      final dSnap = await tx.get(driverRef);

      if (!vSnap.exists || !dSnap.exists) {
        throw Exception('Assigned vehicle or driver record does not exist.');
      }

      final vData = vSnap.data()!;
      final dData = dSnap.data()!;

      if (vData['currentDriverId'] != driverId ||
          dData['assignedVehicleId'] != vehicleId) {
        throw Exception(
          'Security check failed: You are not assigned to this lorry.',
        );
      }

      if (vData['activeTripId'] != null) {
        throw Exception('An active trip is already running for this lorry.');
      }

      createdTrip = TripModel(
        id: tripRef.id,
        vehicleId: vehicleId,
        vehicleRegNo: vData['registrationNumber'] ?? '',
        driverId: driverId,
        driverName: dData['name'] ?? '',
        driverMobile: dData['mobileNumber'] ?? '',
        status: 'active',
        startTime: now,
        startLat: startLat,
        startLng: startLng,
        notes: notes,
      );

      tx.set(tripRef, createdTrip.toMap());
      tx.update(vehicleRef, {
        'activeTripId': tripRef.id,
        'status': 'idle',
        'lastUpdatedAt': Timestamp.fromDate(now),
      });

      final alertRef = _db.collection(FleetConfig.colAlerts).doc();
      tx.set(alertRef, {
        'type': 'trip_start',
        'severity': 'info',
        'vehicleId': vehicleId,
        'vehicleRegNo': createdTrip.vehicleRegNo,
        'driverId': driverId,
        'driverName': createdTrip.driverName,
        'tripId': tripRef.id,
        'message':
            '${createdTrip.vehicleRegNo} started trip with ${createdTrip.driverName}',
        'isRead': false,
        'createdAt': Timestamp.fromDate(now),
      });
    });

    return createdTrip;
  }

  /// Ends an active trip, computes final summary, and clears activeTripId on the vehicle.
  Future<void> endTrip({
    required String tripId,
    required String vehicleId,
    required double finalDistanceKm,
    required double maxSpeedKmh,
    double? endLat,
    double? endLng,
  }) async {
    final now = DateTime.now();

    await _db.runTransaction((tx) async {
      final tripRef = _db.collection(FleetConfig.colTrips).doc(tripId);
      final vehicleRef = _db.collection(FleetConfig.colVehicles).doc(vehicleId);

      final tSnap = await tx.get(tripRef);
      final vSnap = await tx.get(vehicleRef);
      if (!tSnap.exists) return;

      final tData = tSnap.data()!;
      final startTime = (tData['startTime'] as Timestamp?)?.toDate() ?? now;
      final elapsedHours =
          now.difference(startTime).inSeconds.clamp(1, 864000) / 3600.0;
      final avgSpeed = finalDistanceKm > 0 ? finalDistanceKm / elapsedHours : 0.0;

      tx.update(tripRef, {
        'status': 'completed',
        'endTime': Timestamp.fromDate(now),
        'endLat': endLat,
        'endLng': endLng,
        'distanceKm': double.parse(finalDistanceKm.toStringAsFixed(2)),
        'maxSpeedKmh': double.parse(maxSpeedKmh.toStringAsFixed(1)),
        'avgSpeedKmh': double.parse(avgSpeed.toStringAsFixed(1)),
      });

      if (vSnap.exists) {
        final vData = vSnap.data()!;
        final currentOdo = (vData['odometerKm'] ?? 0).toDouble();
        final currentTotal = (vData['totalDistanceKm'] ?? 0).toDouble();
        tx.update(vehicleRef, {
          'activeTripId': null,
          'status': 'parked',
          'parkedSince': Timestamp.fromDate(now),
          'odometerKm':
              double.parse((currentOdo + finalDistanceKm).toStringAsFixed(1)),
          'totalDistanceKm':
              double.parse((currentTotal + finalDistanceKm).toStringAsFixed(1)),
          'lastUpdatedAt': Timestamp.fromDate(now),
        });
      }

      final alertRef = _db.collection(FleetConfig.colAlerts).doc();
      tx.set(alertRef, {
        'type': 'trip_end',
        'severity': 'info',
        'vehicleId': vehicleId,
        'vehicleRegNo': tData['vehicleRegNo'] ?? '',
        'driverId': tData['driverId'],
        'driverName': tData['driverName'],
        'tripId': tripId,
        'message':
            '${tData['vehicleRegNo'] ?? 'Lorry'} completed trip (${finalDistanceKm.toStringAsFixed(1)} km)',
        'isRead': false,
        'createdAt': Timestamp.fromDate(now),
      });
    });
  }

  /// Fetches chronological route points for trip playback.
  Future<List<LocationPoint>> fetchTripRoutePoints(String tripId) async {
    final snap = await _db
        .collection(FleetConfig.colLocations)
        .where('tripId', isEqualTo: tripId)
        .orderBy('recordedAt')
        .get();
    return snap.docs
        .map((d) => LocationPoint.fromFirestore(d.data()))
        .toList();
  }
}
