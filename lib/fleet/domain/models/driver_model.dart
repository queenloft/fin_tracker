import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _parseDriverDate(dynamic v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  return null;
}

class DriverModel {
  final String id;
  final String name;
  final String mobileNumber;
  final String authEmail;
  final String pinCode;
  final String? authUid;
  final String licenseNumber;
  final DateTime? licenseExpiry;
  final String emergencyContact;
  final String? assignedVehicleId;
  final String? assignedVehicleRegNo;
  final String status; // 'active' | 'inactive'
  final DateTime? lastLoginAt;
  final String lastLoginDevice;
  final String lastAuthMethod;
  final int loginCount;
  final String notes;

  const DriverModel({
    required this.id,
    required this.name,
    required this.mobileNumber,
    this.authEmail = '',
    this.pinCode = '',
    this.authUid,
    this.licenseNumber = '',
    this.licenseExpiry,
    this.emergencyContact = '',
    this.assignedVehicleId,
    this.assignedVehicleRegNo,
    this.status = 'active',
    this.lastLoginAt,
    this.lastLoginDevice = '',
    this.lastAuthMethod = '',
    this.loginCount = 0,
    this.notes = '',
  });

  bool get isActive => status == 'active';

  factory DriverModel.fromMap(Map<String, dynamic> map, {required String id}) {
    return DriverModel(
      id: id,
      name: map['name'] ?? '',
      mobileNumber: map['mobileNumber'] ?? '',
      authEmail: map['authEmail'] ?? '',
      pinCode: map['pinCode'] ?? '',
      authUid: map['authUid'],
      licenseNumber: map['licenseNumber'] ?? '',
      licenseExpiry: _parseDriverDate(map['licenseExpiry']),
      emergencyContact: map['emergencyContact'] ?? '',
      assignedVehicleId: map['assignedVehicleId'],
      assignedVehicleRegNo: map['assignedVehicleRegNo'],
      status: map['status'] ?? 'active',
      lastLoginAt: _parseDriverDate(map['lastLoginAt']),
      lastLoginDevice: map['lastLoginDevice'] ?? '',
      lastAuthMethod: map['lastAuthMethod'] ?? '',
      loginCount: (map['loginCount'] ?? 0) as int,
      notes: map['notes'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'mobileNumber': mobileNumber,
      'authEmail': authEmail,
      'pinCode': pinCode,
      'authUid': authUid,
      'licenseNumber': licenseNumber,
      'licenseExpiry': licenseExpiry != null ? Timestamp.fromDate(licenseExpiry!) : null,
      'emergencyContact': emergencyContact,
      'assignedVehicleId': assignedVehicleId,
      'assignedVehicleRegNo': assignedVehicleRegNo,
      'status': status,
      'lastLoginAt': lastLoginAt != null ? Timestamp.fromDate(lastLoginAt!) : null,
      'lastLoginDevice': lastLoginDevice,
      'lastAuthMethod': lastAuthMethod,
      'loginCount': loginCount,
      'notes': notes,
    };
  }
}
