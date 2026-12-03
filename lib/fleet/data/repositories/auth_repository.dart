import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../../core/config/fleet_config.dart';
import '../../core/services/fcm_service.dart';
import '../../core/storage/session_preferences.dart';
import '../../domain/models/fleet_user.dart';
import '../../domain/models/login_audit_log.dart';

class AuthRepository {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentFirebaseUser => _auth.currentUser;

  String get _deviceLabel {
    try {
      return '${Platform.operatingSystem.toUpperCase()} (${Platform.operatingSystemVersion.split('\n').first})';
    } catch (_) {
      return 'Mobile Device';
    }
  }

  /// Normalizes mobile numbers (defaults 10-digit Indian numbers to +91).
  static String normalizeMobile(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'[\s\-]'), '');
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.startsWith('+')) return trimmed;
    if (trimmed.length == 10) return '+91$trimmed';
    return '+$trimmed';
  }

  Future<FleetUser?> getCurrentFleetUser() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    final doc = await _db.collection(FleetConfig.colUsers).doc(user.uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return FleetUser.fromMap(doc.data()!, id: doc.id);
  }

  /// Owner / Admin login with Firebase Email & Password.
  /// If signing in with the default Machan owner account for the first time,
  /// provisions the Firebase Auth owner user and seeds the initial 3 lorries & 3 drivers.
  Future<FleetUser> signInOwner({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    try {
      UserCredential cred;
      try {
        cred = await _auth.signInWithEmailAndPassword(
          email: cleanEmail,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (cleanEmail == FleetConfig.defaultOwnerEmail &&
            password == FleetConfig.defaultOwnerPass &&
            (e.code == 'user-not-found' ||
                e.code == 'invalid-credential' ||
                e.code == 'INVALID_LOGIN_CREDENTIALS')) {
          // Check if default owner user already exists in Firestore; if not, auto-provision
          final existingOwners = await _db
              .collection(FleetConfig.colUsers)
              .where('role', isEqualTo: 'owner')
              .limit(1)
              .get();
          if (existingOwners.docs.isEmpty) {
            cred = await _auth.createUserWithEmailAndPassword(
              email: cleanEmail,
              password: password,
            );
          } else {
            rethrow;
          }
        } else {
          rethrow;
        }
      }

      final uid = cred.user!.uid;
      final userRef = _db.collection(FleetConfig.colUsers).doc(uid);
      final existing = await userRef.get();

      if (existing.exists && existing.data()?['role'] != 'owner') {
        await _logLoginAttempt(
          userId: uid,
          role: existing.data()?['role'] ?? 'driver',
          name: existing.data()?['name'] ?? '',
          identifier: cleanEmail,
          authMethod: 'password',
          success: false,
          failureReason: 'Non-owner account attempted Owner Portal login',
        );
        await _auth.signOut();
        throw Exception('This account does not have Owner / Admin privileges.');
      }

      final prevCount = (existing.data()?['loginCount'] ?? 0) as int;
      final now = DateTime.now();

      final ownerUser = FleetUser(
        uid: uid,
        role: 'owner',
        name: existing.data()?['name'] ?? FleetConfig.defaultOwnerName,
        email: cleanEmail,
        mobileNumber:
            existing.data()?['mobileNumber'] ?? FleetConfig.defaultOwnerMobile,
        isActive: true,
        lastLoginAt: now,
        lastLoginDevice: _deviceLabel,
        lastAuthMethod: 'password',
        loginCount: prevCount + 1,
      );

      await userRef.set({
        ...ownerUser.toMap(),
        'createdAt': existing.data()?['createdAt'] ?? FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await _seedInitialFleetIfEmpty(ownerUid: uid);

      await _logLoginAttempt(
        userId: uid,
        role: 'owner',
        name: ownerUser.name,
        identifier: cleanEmail,
        authMethod: 'password',
        success: true,
      );

      await SessionPreferences.saveLastLoginSummary(
        role: 'owner',
        identifier: cleanEmail,
        name: ownerUser.name,
        authMethod: 'Email + Password',
      );

      await FleetFcmService.instance.initialize(uid: uid, role: 'owner');
      return ownerUser;
    } catch (e) {
      await _logLoginAttempt(
        userId: 'unknown',
        role: 'owner',
        name: 'Owner Attempt',
        identifier: cleanEmail,
        authMethod: 'password',
        success: false,
        failureReason: e.toString(),
      );
      rethrow;
    }
  }

  /// Driver login using Mobile Number + 6-char PIN/Password.
  Future<FleetUser> signInDriverWithPin({
    required String mobileNumber,
    required String pin,
  }) async {
    final normalized = normalizeMobile(mobileNumber);
    final authEmail = FleetConfig.driverAuthEmail(normalized);

    try {
      UserCredential cred;
      try {
        cred = await _auth.signInWithEmailAndPassword(
          email: authEmail,
          password: pin.trim(),
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' ||
            e.code == 'invalid-credential' ||
            e.code == 'INVALID_LOGIN_CREDENTIALS') {
          // Check if driver exists in fleet_drivers (seeded or created by owner) with matching PIN
          final driverSnap = await _db
              .collection(FleetConfig.colDrivers)
              .where('mobileNumber', isEqualTo: normalized)
              .limit(1)
              .get();

          if (driverSnap.docs.isNotEmpty) {
            final dData = driverSnap.docs.first.data();
            if (dData['pinCode'] == pin.trim()) {
              cred = await _auth.createUserWithEmailAndPassword(
                email: authEmail,
                password: pin.trim(),
              );
            } else {
              throw Exception('Invalid mobile number or PIN.');
            }
          } else {
            rethrow;
          }
        } else {
          rethrow;
        }
      }

      return await _finalizeDriverLogin(
        uid: cred.user!.uid,
        mobile: normalized,
        authMethod: 'pin',
      );
    } catch (e) {
      await _logLoginAttempt(
        userId: 'unknown',
        role: 'driver',
        name: 'Driver Attempt',
        identifier: normalized,
        authMethod: 'pin',
        success: false,
        failureReason: e.toString(),
      );
      rethrow;
    }
  }

  Future<void> verifyDriverPhoneNumber({
    required String mobileNumber,
    required void Function(String verificationId, int? resendToken) codeSent,
    required void Function(FirebaseAuthException error) verificationFailed,
    required void Function(PhoneAuthCredential credential) verificationCompleted,
    required void Function(String verificationId) codeAutoRetrievalTimeout,
  }) async {
    final normalized = normalizeMobile(mobileNumber);
    await _auth.verifyPhoneNumber(
      phoneNumber: normalized,
      verificationCompleted: verificationCompleted,
      verificationFailed: verificationFailed,
      codeSent: codeSent,
      codeAutoRetrievalTimeout: codeAutoRetrievalTimeout,
    );
  }

  Future<FleetUser> signInDriverWithPhoneCredential({
    required PhoneAuthCredential credential,
    required String mobileNumber,
  }) async {
    final normalized = normalizeMobile(mobileNumber);
    try {
      final cred = await _auth.signInWithCredential(credential);
      return await _finalizeDriverLogin(
        uid: cred.user!.uid,
        mobile: normalized,
        authMethod: 'otp',
      );
    } catch (e) {
      await _logLoginAttempt(
        userId: 'unknown',
        role: 'driver',
        name: 'Driver OTP Attempt',
        identifier: normalized,
        authMethod: 'otp',
        success: false,
        failureReason: e.toString(),
      );
      rethrow;
    }
  }

  Future<FleetUser> _finalizeDriverLogin({
    required String uid,
    required String mobile,
    required String authMethod,
  }) async {
    final driverSnap = await _db
        .collection(FleetConfig.colDrivers)
        .where('mobileNumber', isEqualTo: mobile)
        .limit(1)
        .get();

    if (driverSnap.docs.isEmpty) {
      await _auth.signOut();
      throw Exception(
        'No driver profile registered for $mobile. Ask Fleet Owner to add you.',
      );
    }

    final driverDoc = driverSnap.docs.first;
    final d = driverDoc.data();

    if ((d['status'] ?? 'active') != 'active') {
      await _auth.signOut();
      throw Exception('Your driver account has been deactivated by the Owner.');
    }

    final now = DateTime.now();
    final prevCount = (d['loginCount'] ?? 0) as int;
    final assignedVehicleId = d['assignedVehicleId'] as String?;
    final assignedVehicleRegNo = d['assignedVehicleRegNo'] as String?;
    final driverName = d['name'] ?? 'Driver';

    await driverDoc.reference.set({
      'authUid': uid,
      'lastLoginAt': Timestamp.fromDate(now),
      'lastLoginDevice': _deviceLabel,
      'lastAuthMethod': authMethod,
      'loginCount': prevCount + 1,
    }, SetOptions(merge: true));

    final fleetUser = FleetUser(
      uid: uid,
      role: 'driver',
      name: driverName,
      email: d['authEmail'] ?? FleetConfig.driverAuthEmail(mobile),
      mobileNumber: mobile,
      driverId: driverDoc.id,
      assignedVehicleId: assignedVehicleId,
      isActive: true,
      lastLoginAt: now,
      lastLoginDevice: _deviceLabel,
      lastAuthMethod: authMethod,
      loginCount: prevCount + 1,
    );

    await _db.collection(FleetConfig.colUsers).doc(uid).set(
          fleetUser.toMap(),
          SetOptions(merge: true),
        );

    await _logLoginAttempt(
      userId: uid,
      role: 'driver',
      name: driverName,
      identifier: mobile,
      authMethod: authMethod,
      success: true,
      vehicleId: assignedVehicleId,
      vehicleRegNo: assignedVehicleRegNo,
    );

    await SessionPreferences.saveLastLoginSummary(
      role: 'driver',
      identifier: mobile,
      name: driverName,
      authMethod: authMethod == 'otp' ? 'Mobile + OTP' : 'Mobile + PIN',
      vehicleRegNo: assignedVehicleRegNo,
    );

    await FleetFcmService.instance.initialize(uid: uid, role: 'driver');
    return fleetUser;
  }

  /// Creates a Firebase Auth credential for a new driver using a secondary FirebaseApp
  /// so the currently signed-in Owner is NOT signed out.
  Future<String?> provisionDriverAuthAccount({
    required String mobileNumber,
    required String pin,
  }) async {
    final normalized = normalizeMobile(mobileNumber);
    final email = FleetConfig.driverAuthEmail(normalized);
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: 'DriverProvisionApp_${DateTime.now().millisecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: pin,
      );
      final uid = cred.user?.uid;
      await secondaryAuth.signOut();
      return uid;
    } on FirebaseAuthException catch (e) {
      debugPrint('Driver auth provision note (${e.code}): ${e.message}');
      return null;
    } finally {
      await secondaryApp?.delete();
    }
  }

  /// Seeds the initial 3 lorries and 3 drivers into Firestore if none exist yet.
  Future<void> _seedInitialFleetIfEmpty({required String ownerUid}) async {
    final vehiclesSnap = await _db.collection(FleetConfig.colVehicles).limit(1).get();
    if (vehiclesSnap.docs.isNotEmpty) return;

    final batch = _db.batch();
    final now = DateTime.now();

    for (var i = 0; i < FleetConfig.seedDrivers.length; i++) {
      final seed = FleetConfig.seedDrivers[i];
      final vehicleRef = _db.collection(FleetConfig.colVehicles).doc(seed.vehicleId);
      final driverRef = _db.collection(FleetConfig.colDrivers).doc(seed.driverId);

      batch.set(vehicleRef, {
        'registrationNumber': seed.vehicleRegNo,
        'model': seed.vehicleModel,
        'make': seed.vehicleModel.split(' ').first,
        'year': 2022 + (i % 3),
        'capacityTons': i == 0 ? 28.0 : (i == 1 ? 25.0 : 21.0),
        'fuelType': 'Diesel',
        'currentDriverId': seed.driverId,
        'currentDriverName': seed.name,
        'currentDriverMobile': seed.mobile,
        'activeTripId': null,
        'status': 'offline',
        'lastLocation': null,
        'odometerKm': 42000.0 + (i * 11500),
        'totalDistanceKm': 0.0,
        'overspeedLimitKmh': FleetConfig.defaultOverspeedLimitKmh,
        'insurance': {
          'provider': 'New India Assurance',
          'policyNumber': 'NIA-LORRY-2026-00${i + 1}',
          'expiryDate': Timestamp.fromDate(now.add(Duration(days: 45 + i * 30))),
        },
        'fitnessExpiry': Timestamp.fromDate(now.add(Duration(days: 90 + i * 25))),
        'permitExpiry': Timestamp.fromDate(now.add(Duration(days: 120 + i * 20))),
        'createdBy': ownerUid,
        'createdAt': FieldValue.serverTimestamp(),
        'lastUpdatedAt': FieldValue.serverTimestamp(),
      });

      batch.set(driverRef, {
        'name': seed.name,
        'mobileNumber': seed.mobile,
        'authEmail': FleetConfig.driverAuthEmail(seed.mobile),
        'pinCode': seed.pin,
        'authUid': null,
        'licenseNumber': seed.licenseNo,
        'licenseExpiry': Timestamp.fromDate(now.add(const Duration(days: 720))),
        'emergencyContact': FleetConfig.defaultOwnerMobile,
        'assignedVehicleId': seed.vehicleId,
        'assignedVehicleRegNo': seed.vehicleRegNo,
        'status': 'active',
        'loginCount': 0,
        'lastLoginDevice': '',
        'lastAuthMethod': '',
        'notes': 'Initial fleet driver',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
  }

  Future<void> _logLoginAttempt({
    required String userId,
    required String role,
    required String name,
    required String identifier,
    required String authMethod,
    required bool success,
    String failureReason = '',
    String? vehicleId,
    String? vehicleRegNo,
  }) async {
    try {
      final log = LoginAuditLog(
        id: '',
        userId: userId,
        role: role,
        name: name,
        identifier: identifier,
        authMethod: authMethod,
        success: success,
        failureReason: failureReason,
        deviceInfo: _deviceLabel,
        vehicleId: vehicleId,
        vehicleRegNo: vehicleRegNo,
        timestamp: DateTime.now(),
      );
      await _db.collection(FleetConfig.colLoginLogs).add(log.toMap());
    } catch (e) {
      debugPrint('Audit log write skipped: $e');
    }
  }

  Stream<List<LoginAuditLog>> watchLoginAuditLogs({int limit = 50}) {
    return _db
        .collection(FleetConfig.colLoginLogs)
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => LoginAuditLog.fromMap(d.data(), id: d.id))
            .toList());
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }
}
