import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _parseMaintDate(dynamic v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  return null;
}

class MaintenanceRecord {
  final String id;
  final String vehicleId;
  final String vehicleRegNo;
  final String type; // oil_change | tyre | brake | engine | insurance | permit | fitness | general_service | other
  final String title;
  final String description;
  final double cost;
  final double odometerAtService;
  final DateTime serviceDate;
  final DateTime? nextServiceDate;
  final double? nextServiceOdometerKm;
  final String workshopName;
  final String mechanicName;
  final String mechanicPhone;
  final String billNumber;
  final String status; // scheduled | in_progress | completed

  const MaintenanceRecord({
    required this.id,
    required this.vehicleId,
    required this.vehicleRegNo,
    required this.type,
    required this.title,
    this.description = '',
    this.cost = 0,
    this.odometerAtService = 0,
    required this.serviceDate,
    this.nextServiceDate,
    this.nextServiceOdometerKm,
    this.workshopName = '',
    this.mechanicName = '',
    this.mechanicPhone = '',
    this.billNumber = '',
    this.status = 'completed',
  });

  bool get isDueSoon {
    if (nextServiceDate == null) return false;
    final daysLeft = nextServiceDate!.difference(DateTime.now()).inDays;
    return daysLeft <= 15;
  }

  factory MaintenanceRecord.fromMap(Map<String, dynamic> map, {required String id}) {
    return MaintenanceRecord(
      id: id,
      vehicleId: map['vehicleId'] ?? '',
      vehicleRegNo: map['vehicleRegNo'] ?? '',
      type: map['type'] ?? 'general_service',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      cost: (map['cost'] ?? 0).toDouble(),
      odometerAtService: (map['odometerAtService'] ?? 0).toDouble(),
      serviceDate: _parseMaintDate(map['serviceDate']) ?? DateTime.now(),
      nextServiceDate: _parseMaintDate(map['nextServiceDate']),
      nextServiceOdometerKm: (map['nextServiceOdometerKm'] as num?)?.toDouble(),
      workshopName: map['workshopName'] ?? '',
      mechanicName: map['mechanicName'] ?? '',
      mechanicPhone: map['mechanicPhone'] ?? '',
      billNumber: map['billNumber'] ?? '',
      status: map['status'] ?? 'completed',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'vehicleId': vehicleId,
      'vehicleRegNo': vehicleRegNo,
      'type': type,
      'title': title,
      'description': description,
      'cost': cost,
      'odometerAtService': odometerAtService,
      'serviceDate': Timestamp.fromDate(serviceDate),
      'nextServiceDate':
          nextServiceDate != null ? Timestamp.fromDate(nextServiceDate!) : null,
      'nextServiceOdometerKm': nextServiceOdometerKm,
      'workshopName': workshopName,
      'mechanicName': mechanicName,
      'mechanicPhone': mechanicPhone,
      'billNumber': billNumber,
      'status': status,
    };
  }
}
