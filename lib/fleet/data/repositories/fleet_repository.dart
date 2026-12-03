import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/config/fleet_config.dart';
import '../../domain/models/driver_model.dart';
import '../../domain/models/vehicle_model.dart';
import 'auth_repository.dart';

class FleetRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<VehicleModel>> watchAllVehicles() {
    return _db
        .collection(FleetConfig.colVehicles)
        .orderBy('registrationNumber')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => VehicleModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Stream<VehicleModel?> watchVehicleById(String vehicleId) {
    return _db
        .collection(FleetConfig.colVehicles)
        .doc(vehicleId)
        .snapshots()
        .map((d) => d.exists && d.data() != null
            ? VehicleModel.fromMap(d.data()!, id: d.id)
            : null);
  }

  Stream<List<DriverModel>> watchAllDrivers() {
    return _db
        .collection(FleetConfig.colDrivers)
        .orderBy('name')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => DriverModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Future<void> addVehicle(VehicleModel vehicle) async {
    await _db.collection(FleetConfig.colVehicles).add({
      ...vehicle.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'lastUpdatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateVehicle(VehicleModel vehicle) async {
    await _db.collection(FleetConfig.colVehicles).doc(vehicle.id).set({
      ...vehicle.toMap(),
      'lastUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> updateOverspeedLimit(String vehicleId, double limitKmh) async {
    await _db.collection(FleetConfig.colVehicles).doc(vehicleId).update({
      'overspeedLimitKmh': limitKmh,
    });
  }

  Future<void> createDriver({
    required String name,
    required String mobileNumber,
    required String pinCode,
    required String licenseNumber,
    DateTime? licenseExpiry,
    String emergencyContact = '',
    String notes = '',
    required AuthRepository authRepo,
  }) async {
    final normalized = AuthRepository.normalizeMobile(mobileNumber);
    final authUid = await authRepo.provisionDriverAuthAccount(
      mobileNumber: normalized,
      pin: pinCode,
    );

    await _db.collection(FleetConfig.colDrivers).add({
      'name': name.trim(),
      'mobileNumber': normalized,
      'authEmail': FleetConfig.driverAuthEmail(normalized),
      'pinCode': pinCode.trim(),
      'authUid': authUid,
      'licenseNumber': licenseNumber.trim(),
      'licenseExpiry':
          licenseExpiry != null ? Timestamp.fromDate(licenseExpiry) : null,
      'emergencyContact': emergencyContact.trim(),
      'assignedVehicleId': null,
      'assignedVehicleRegNo': null,
      'status': 'active',
      'loginCount': 0,
      'lastLoginDevice': '',
      'lastAuthMethod': '',
      'notes': notes.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateDriver(DriverModel driver) async {
    await _db.collection(FleetConfig.colDrivers).doc(driver.id).set({
      'name': driver.name,
      'mobileNumber': AuthRepository.normalizeMobile(driver.mobileNumber),
      'pinCode': driver.pinCode,
      'licenseNumber': driver.licenseNumber,
      'licenseExpiry': driver.licenseExpiry != null
          ? Timestamp.fromDate(driver.licenseExpiry!)
          : null,
      'emergencyContact': driver.emergencyContact,
      'notes': driver.notes,
    }, SetOptions(merge: true));

    if (driver.assignedVehicleId != null) {
      await _db
          .collection(FleetConfig.colVehicles)
          .doc(driver.assignedVehicleId)
          .set({
        'currentDriverName': driver.name,
        'currentDriverMobile': AuthRepository.normalizeMobile(driver.mobileNumber),
      }, SetOptions(merge: true));
    }
  }

  Future<void> toggleDriverStatus(DriverModel driver, bool makeActive) async {
    final newStatus = makeActive ? 'active' : 'inactive';
    await _db.collection(FleetConfig.colDrivers).doc(driver.id).update({
      'status': newStatus,
    });
    if (driver.authUid != null && driver.authUid!.isNotEmpty) {
      await _db.collection(FleetConfig.colUsers).doc(driver.authUid).set({
        'isActive': makeActive,
      }, SetOptions(merge: true));
    }
    // If deactivating, unassign from vehicle
    if (!makeActive && driver.assignedVehicleId != null) {
      await unassignDriverFromVehicle(driver.assignedVehicleId!);
    }
  }

  /// Atomically assigns one driver to a vehicle (enforcing 1 active driver per vehicle).
  Future<void> assignDriverToVehicle({
    required String vehicleId,
    required String driverId,
  }) async {
    await _db.runTransaction((tx) async {
      final vehicleRef = _db.collection(FleetConfig.colVehicles).doc(vehicleId);
      final driverRef = _db.collection(FleetConfig.colDrivers).doc(driverId);

      final vehicleSnap = await tx.get(vehicleRef);
      final driverSnap = await tx.get(driverRef);

      if (!vehicleSnap.exists || !driverSnap.exists) {
        throw Exception('Vehicle or driver record not found.');
      }

      final vehicleData = vehicleSnap.data()!;
      final driverData = driverSnap.data()!;

      if (driverData['status'] != 'active') {
        throw Exception('Cannot assign a deactivated driver.');
      }

      // Clear previous driver currently on this vehicle
      final prevDriverId = vehicleData['currentDriverId'] as String?;
      if (prevDriverId != null && prevDriverId != driverId) {
        final prevDriverRef =
            _db.collection(FleetConfig.colDrivers).doc(prevDriverId);
        tx.update(prevDriverRef, {
          'assignedVehicleId': null,
          'assignedVehicleRegNo': null,
        });
      }

      // Clear previous vehicle currently assigned to this driver
      final prevVehicleId = driverData['assignedVehicleId'] as String?;
      if (prevVehicleId != null && prevVehicleId != vehicleId) {
        final prevVehRef =
            _db.collection(FleetConfig.colVehicles).doc(prevVehicleId);
        tx.update(prevVehRef, {
          'currentDriverId': null,
          'currentDriverName': null,
          'currentDriverMobile': null,
        });
      }

      final regNo = vehicleData['registrationNumber'] ?? '';
      final driverName = driverData['name'] ?? '';
      final driverMobile = driverData['mobileNumber'] ?? '';

      tx.update(vehicleRef, {
        'currentDriverId': driverId,
        'currentDriverName': driverName,
        'currentDriverMobile': driverMobile,
      });

      tx.update(driverRef, {
        'assignedVehicleId': vehicleId,
        'assignedVehicleRegNo': regNo,
      });

      final authUid = driverData['authUid'] as String?;
      if (authUid != null && authUid.isNotEmpty) {
        tx.set(
          _db.collection(FleetConfig.colUsers).doc(authUid),
          {'assignedVehicleId': vehicleId},
          SetOptions(merge: true),
        );
      }
    });
  }

  Future<void> unassignDriverFromVehicle(String vehicleId) async {
    await _db.runTransaction((tx) async {
      final vehicleRef = _db.collection(FleetConfig.colVehicles).doc(vehicleId);
      final vehicleSnap = await tx.get(vehicleRef);
      if (!vehicleSnap.exists) return;
      final prevDriverId = vehicleSnap.data()?['currentDriverId'] as String?;

      tx.update(vehicleRef, {
        'currentDriverId': null,
        'currentDriverName': null,
        'currentDriverMobile': null,
      });

      if (prevDriverId != null) {
        final dRef = _db.collection(FleetConfig.colDrivers).doc(prevDriverId);
        final dSnap = await tx.get(dRef);
        tx.update(dRef, {
          'assignedVehicleId': null,
          'assignedVehicleRegNo': null,
        });
        final authUid = dSnap.data()?['authUid'] as String?;
        if (authUid != null && authUid.isNotEmpty) {
          tx.set(
            _db.collection(FleetConfig.colUsers).doc(authUid),
            {'assignedVehicleId': null},
            SetOptions(merge: true),
          );
        }
      }
    });
  }
}
