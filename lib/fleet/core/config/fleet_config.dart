/// Fleet-wide operational thresholds, Firestore collection names, and initial login details.
class FleetConfig {
  // Firestore collection names (isolated cleanly inside Firebase project goldscheme-b4f0e)
  static const String colUsers = 'fleet_users';
  static const String colDrivers = 'fleet_drivers';
  static const String colVehicles = 'fleet_vehicles';
  static const String colTrips = 'fleet_trips';
  static const String colLocations = 'fleet_location_history';
  static const String colAlerts = 'fleet_alerts';
  static const String colMaintenance = 'fleet_maintenance';
  static const String colExpenses = 'fleet_expenses';
  static const String colLoginLogs = 'fleet_login_logs';

  // GPS & Status Thresholds
  static const int movingUploadIntervalSec = 12; // 10-15s while moving
  static const int idleUploadIntervalSec = 45; // adaptive interval while idle
  static const double movingSpeedThresholdKmh = 5.0;
  static const int parkedThresholdSec = 300; // 5 minutes stationary => parked
  static const int offlineThresholdSec = 120; // >2 minutes stale => offline
  static const double maxAccuracyForDistanceM = 40.0;
  static const double minDistanceStepM = 15.0;
  static const double maxPlausibleSpeedKmh = 150.0;
  static const double defaultOverspeedLimitKmh = 75.0;

  // Initial Owner ("Machan") & 3 Drivers Reference Credentials
  // Displayed clearly in the Login Details panel so Machan can see & test all logins easily.
  static const String defaultOwnerEmail = 'machan.owner@fleet.app';
  static const String defaultOwnerPass = 'Machan@2026';
  static const String defaultOwnerName = 'Machan (Fleet Owner)';
  static const String defaultOwnerMobile = '+919876543200';

  static const List<SeedDriverAccount> seedDrivers = [
    SeedDriverAccount(
      driverId: 'driver_1',
      name: 'Murugan S',
      mobile: '+919876543201',
      pin: '111122',
      vehicleId: 'lorry_1',
      vehicleRegNo: 'TN-09-AB-1001',
      vehicleModel: 'Tata Prima 5530.S',
      licenseNo: 'TN09-20190011223',
    ),
    SeedDriverAccount(
      driverId: 'driver_2',
      name: 'Karthik R',
      mobile: '+919876543202',
      pin: '222233',
      vehicleId: 'lorry_2',
      vehicleRegNo: 'TN-09-CD-2002',
      vehicleModel: 'Ashok Leyland 4220',
      licenseNo: 'TN09-20200044556',
    ),
    SeedDriverAccount(
      driverId: 'driver_3',
      name: 'Senthil K',
      mobile: '+919876543203',
      pin: '333344',
      vehicleId: 'lorry_3',
      vehicleRegNo: 'TN-09-EF-3003',
      vehicleModel: 'BharatBenz 3528C',
      licenseNo: 'TN09-20180077889',
    ),
  ];

  /// Maps a driver's mobile number to a synthetic Firebase Auth email so drivers
  /// can log in seamlessly with Mobile + PIN/Password without hitting SMS OTP quotas,
  /// while also supporting real Firebase Phone OTP login.
  static String driverAuthEmail(String mobile) {
    final digits = mobile.replaceAll(RegExp(r'[^0-9]'), '');
    return 'driver_$digits@machanfleet.app';
  }
}

class SeedDriverAccount {
  final String driverId;
  final String name;
  final String mobile;
  final String pin;
  final String vehicleId;
  final String vehicleRegNo;
  final String vehicleModel;
  final String licenseNo;

  const SeedDriverAccount({
    required this.driverId,
    required this.name,
    required this.mobile,
    required this.pin,
    required this.vehicleId,
    required this.vehicleRegNo,
    required this.vehicleModel,
    required this.licenseNo,
  });
}
