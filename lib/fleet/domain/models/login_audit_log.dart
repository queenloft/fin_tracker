import 'package:cloud_firestore/cloud_firestore.dart';

class LoginAuditLog {
  final String id;
  final String userId;
  final String role; // owner | driver
  final String name;
  final String identifier; // email or mobile
  final String authMethod; // password | pin | otp
  final bool success;
  final String failureReason;
  final String deviceInfo;
  final String? vehicleId;
  final String? vehicleRegNo;
  final DateTime timestamp;

  const LoginAuditLog({
    required this.id,
    required this.userId,
    required this.role,
    required this.name,
    required this.identifier,
    required this.authMethod,
    required this.success,
    this.failureReason = '',
    this.deviceInfo = '',
    this.vehicleId,
    this.vehicleRegNo,
    required this.timestamp,
  });

  factory LoginAuditLog.fromMap(Map<String, dynamic> map, {required String id}) {
    final ts = map['timestamp'];
    DateTime time = DateTime.now();
    if (ts is Timestamp) time = ts.toDate();
    if (ts is String) time = DateTime.tryParse(ts) ?? time;

    return LoginAuditLog(
      id: id,
      userId: map['userId'] ?? '',
      role: map['role'] ?? 'driver',
      name: map['name'] ?? '',
      identifier: map['identifier'] ?? '',
      authMethod: map['authMethod'] ?? 'password',
      success: map['success'] ?? true,
      failureReason: map['failureReason'] ?? '',
      deviceInfo: map['deviceInfo'] ?? '',
      vehicleId: map['vehicleId'],
      vehicleRegNo: map['vehicleRegNo'],
      timestamp: time,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'role': role,
      'name': name,
      'identifier': identifier,
      'authMethod': authMethod,
      'success': success,
      'failureReason': failureReason,
      'deviceInfo': deviceInfo,
      'vehicleId': vehicleId,
      'vehicleRegNo': vehicleRegNo,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }
}
