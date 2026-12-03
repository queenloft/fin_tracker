import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/alert_repository.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/expense_repository.dart';
import '../../data/repositories/fleet_repository.dart';
import '../../data/repositories/maintenance_repository.dart';
import '../../data/repositories/trip_repository.dart';
import '../../domain/models/driver_model.dart';
import '../../domain/models/fleet_alert.dart';
import '../../domain/models/fleet_expense.dart';
import '../../domain/models/fleet_user.dart';
import '../../domain/models/login_audit_log.dart';
import '../../domain/models/maintenance_record.dart';
import '../../domain/models/trip_model.dart';
import '../../domain/models/vehicle_model.dart';

final authRepositoryProvider = Provider<AuthRepository>((_) => AuthRepository());
final fleetRepositoryProvider = Provider<FleetRepository>((_) => FleetRepository());
final tripRepositoryProvider = Provider<TripRepository>((_) => TripRepository());
final maintenanceRepositoryProvider =
    Provider<MaintenanceRepository>((_) => MaintenanceRepository());
final expenseRepositoryProvider =
    Provider<ExpenseRepository>((_) => ExpenseRepository());
final alertRepositoryProvider = Provider<AlertRepository>((_) => AlertRepository());

final firebaseAuthStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

final currentFleetUserProvider = FutureProvider<FleetUser?>((ref) async {
  final fbUser = ref.watch(firebaseAuthStateProvider).valueOrNull;
  if (fbUser == null) return null;
  return ref.read(authRepositoryProvider).getCurrentFleetUser();
});

final vehiclesStreamProvider = StreamProvider<List<VehicleModel>>((ref) {
  return ref.watch(fleetRepositoryProvider).watchAllVehicles();
});

final vehicleByIdProvider =
    StreamProvider.family<VehicleModel?, String>((ref, vehicleId) {
  return ref.watch(fleetRepositoryProvider).watchVehicleById(vehicleId);
});

final driversStreamProvider = StreamProvider<List<DriverModel>>((ref) {
  return ref.watch(fleetRepositoryProvider).watchAllDrivers();
});

final allTripsStreamProvider = StreamProvider<List<TripModel>>((ref) {
  return ref.watch(tripRepositoryProvider).watchTrips(limit: 80);
});

final vehicleTripsProvider =
    StreamProvider.family<List<TripModel>, String>((ref, vehicleId) {
  return ref.watch(tripRepositoryProvider).watchTrips(vehicleId: vehicleId);
});

final driverTripsProvider =
    StreamProvider.family<List<TripModel>, String>((ref, driverId) {
  return ref.watch(tripRepositoryProvider).watchTrips(driverId: driverId);
});

final activeVehicleTripProvider =
    StreamProvider.family<TripModel?, ({String vehicleId, String driverId})>(
        (ref, args) {
  return ref
      .watch(tripRepositoryProvider)
      .watchActiveTripForVehicle(args.vehicleId, driverId: args.driverId);
});

final alertsStreamProvider = StreamProvider<List<FleetAlert>>((ref) {
  return ref.watch(alertRepositoryProvider).watchAlerts(limit: 100);
});

final unreadAlertCountProvider = Provider<int>((ref) {
  final alerts = ref.watch(alertsStreamProvider).valueOrNull ?? const [];
  return alerts.where((a) => !a.isRead).length;
});

final allMaintenanceStreamProvider =
    StreamProvider<List<MaintenanceRecord>>((ref) {
  return ref.watch(maintenanceRepositoryProvider).watchRecords();
});

final vehicleMaintenanceProvider =
    StreamProvider.family<List<MaintenanceRecord>, String>((ref, vehicleId) {
  return ref
      .watch(maintenanceRepositoryProvider)
      .watchRecords(vehicleId: vehicleId);
});

final allExpensesStreamProvider = StreamProvider<List<FleetExpense>>((ref) {
  return ref.watch(expenseRepositoryProvider).watchExpenses();
});

final vehicleExpensesProvider =
    StreamProvider.family<List<FleetExpense>, String>((ref, vehicleId) {
  return ref.watch(expenseRepositoryProvider).watchExpenses(vehicleId: vehicleId);
});

final loginAuditLogsProvider = StreamProvider<List<LoginAuditLog>>((ref) {
  return ref.watch(authRepositoryProvider).watchLoginAuditLogs(limit: 60);
});
