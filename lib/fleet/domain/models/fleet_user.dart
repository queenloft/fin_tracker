import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _parseDate(dynamic v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is String) return DateTime.tryParse(v);
  return null;
}

class FleetUser {
  final String uid;
  final String role; // 'owner' | 'driver'
  final String name;
  final String email;
  final String mobileNumber;
  final String? driverId;
  final String? assignedVehicleId;
  final bool isActive;
  final String? fcmToken;
  final DateTime? lastLoginAt;
  final String lastLoginDevice;
  final String lastAuthMethod;
  final int loginCount;

  const FleetUser({
    required this.uid,
    required this.role,
    required this.name,
    this.email = '',
    this.mobileNumber = '',
    this.driverId,
    this.assignedVehicleId,
    this.isActive = true,
    this.fcmToken,
    this.lastLoginAt,
    this.lastLoginDevice = '',
    this.lastAuthMethod = 'password',
    this.loginCount = 0,
  });

  bool get isOwner => role == 'owner';
  bool get isDriver => role == 'driver';

  factory FleetUser.fromMap(Map<String, dynamic> map, {String? id}) {
    return FleetUser(
      uid: id ?? map['uid'] ?? '',
      role: map['role'] ?? 'driver',
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      mobileNumber: map['mobileNumber'] ?? '',
      driverId: map['driverId'],
      assignedVehicleId: map['assignedVehicleId'],
      isActive: map['isActive'] ?? true,
      fcmToken: map['fcmToken'],
      lastLoginAt: _parseDate(map['lastLoginAt']),
      lastLoginDevice: map['lastLoginDevice'] ?? '',
      lastAuthMethod: map['lastAuthMethod'] ?? 'password',
      loginCount: (map['loginCount'] ?? 0) as int,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'role': role,
      'name': name,
      'email': email,
      'mobileNumber': mobileNumber,
      'driverId': driverId,
      'assignedVehicleId': assignedVehicleId,
      'isActive': isActive,
      'fcmToken': fcmToken,
      'lastLoginAt': lastLoginAt != null ? Timestamp.fromDate(lastLoginAt!) : null,
      'lastLoginDevice': lastLoginDevice,
      'lastAuthMethod': lastAuthMethod,
      'loginCount': loginCount,
    };
  }
}
