import 'package:cloud_firestore/cloud_firestore.dart';

class FleetExpense {
  final String id;
  final String vehicleId;
  final String vehicleRegNo;
  final String? tripId;
  final String? driverId;
  final String? driverName;
  final String category; // fuel | toll | driver_bata | maintenance | tyre | permit_tax | loading | other
  final double amount;
  final double? quantityLiters;
  final double? odometerKm;
  final String description;
  final String paymentMode; // cash | upi | card | credit
  final DateTime expenseDate;
  final String createdByRole;
  final String createdByName;

  const FleetExpense({
    required this.id,
    required this.vehicleId,
    required this.vehicleRegNo,
    this.tripId,
    this.driverId,
    this.driverName,
    required this.category,
    required this.amount,
    this.quantityLiters,
    this.odometerKm,
    this.description = '',
    this.paymentMode = 'cash',
    required this.expenseDate,
    this.createdByRole = 'owner',
    this.createdByName = '',
  });

  static const List<String> categories = [
    'fuel',
    'toll',
    'driver_bata',
    'maintenance',
    'tyre',
    'permit_tax',
    'loading',
    'other',
  ];

  static String labelForCategory(String cat) {
    switch (cat) {
      case 'fuel':
        return 'Diesel / Fuel';
      case 'toll':
        return 'Toll / FASTag';
      case 'driver_bata':
        return 'Driver Bata';
      case 'maintenance':
        return 'Repair / Service';
      case 'tyre':
        return 'Tyre / Puncture';
      case 'permit_tax':
        return 'Permit / Tax / RTO';
      case 'loading':
        return 'Loading / Unloading';
      default:
        return 'Other Expense';
    }
  }

  factory FleetExpense.fromMap(Map<String, dynamic> map, {required String id}) {
    final ts = map['expenseDate'];
    DateTime date = DateTime.now();
    if (ts is Timestamp) date = ts.toDate();
    if (ts is String) date = DateTime.tryParse(ts) ?? date;

    return FleetExpense(
      id: id,
      vehicleId: map['vehicleId'] ?? '',
      vehicleRegNo: map['vehicleRegNo'] ?? '',
      tripId: map['tripId'],
      driverId: map['driverId'],
      driverName: map['driverName'],
      category: map['category'] ?? 'other',
      amount: (map['amount'] ?? 0).toDouble(),
      quantityLiters: (map['quantityLiters'] as num?)?.toDouble(),
      odometerKm: (map['odometerKm'] as num?)?.toDouble(),
      description: map['description'] ?? '',
      paymentMode: map['paymentMode'] ?? 'cash',
      expenseDate: date,
      createdByRole: map['createdByRole'] ?? 'owner',
      createdByName: map['createdByName'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'vehicleId': vehicleId,
      'vehicleRegNo': vehicleRegNo,
      'tripId': tripId,
      'driverId': driverId,
      'driverName': driverName,
      'category': category,
      'amount': amount,
      'quantityLiters': quantityLiters,
      'odometerKm': odometerKm,
      'description': description,
      'paymentMode': paymentMode,
      'expenseDate': Timestamp.fromDate(expenseDate),
      'createdByRole': createdByRole,
      'createdByName': createdByName,
    };
  }
}
