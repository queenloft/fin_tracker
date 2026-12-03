import 'package:shared_preferences/shared_preferences.dart';

/// Persists active tracking state and last login session metadata for display on Login Screen.
class SessionPreferences {
  static const _kLastRole = 'fleet_last_role';
  static const _kLastIdentifier = 'fleet_last_identifier';
  static const _kLastName = 'fleet_last_name';
  static const _kLastLoginAt = 'fleet_last_login_at';
  static const _kLastVehicleReg = 'fleet_last_vehicle_reg';
  static const _kLastAuthMethod = 'fleet_last_auth_method';

  // Background service keys
  static const kActiveTripId = 'fleet_active_trip_id';
  static const kActiveVehicleId = 'fleet_active_vehicle_id';
  static const kActiveVehicleReg = 'fleet_active_vehicle_reg';
  static const kActiveDriverId = 'fleet_active_driver_id';
  static const kActiveDriverName = 'fleet_active_driver_name';
  static const kOverspeedLimit = 'fleet_overspeed_limit';
  static const kTripDistanceKm = 'fleet_trip_distance_km';
  static const kTripLastLat = 'fleet_trip_last_lat';
  static const kTripLastLng = 'fleet_trip_last_lng';
  static const kTripLastTimeMs = 'fleet_trip_last_time_ms';
  static const kTripMaxSpeed = 'fleet_trip_max_speed';
  static const kStationarySinceMs = 'fleet_stationary_since_ms';
  static const kLastOverspeedAlertMs = 'fleet_last_overspeed_alert_ms';
  static const kLastSpeedKmh = 'fleet_last_speed_kmh';
  static const kLastAccuracyM = 'fleet_last_accuracy_m';
  static const kLastGpsStatus = 'fleet_last_gps_status';

  static Future<void> saveLastLoginSummary({
    required String role,
    required String identifier,
    required String name,
    required String authMethod,
    String? vehicleRegNo,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastRole, role);
    await prefs.setString(_kLastIdentifier, identifier);
    await prefs.setString(_kLastName, name);
    await prefs.setString(_kLastAuthMethod, authMethod);
    await prefs.setString(_kLastLoginAt, DateTime.now().toIso8601String());
    if (vehicleRegNo != null && vehicleRegNo.isNotEmpty) {
      await prefs.setString(_kLastVehicleReg, vehicleRegNo);
    } else {
      await prefs.remove(_kLastVehicleReg);
    }
  }

  static Future<Map<String, String>?> getLastLoginSummary() async {
    final prefs = await SharedPreferences.getInstance();
    final identifier = prefs.getString(_kLastIdentifier);
    if (identifier == null || identifier.isEmpty) return null;
    return {
      'role': prefs.getString(_kLastRole) ?? '',
      'identifier': identifier,
      'name': prefs.getString(_kLastName) ?? '',
      'authMethod': prefs.getString(_kLastAuthMethod) ?? '',
      'lastLoginAt': prefs.getString(_kLastLoginAt) ?? '',
      'vehicleRegNo': prefs.getString(_kLastVehicleReg) ?? '',
    };
  }
}
