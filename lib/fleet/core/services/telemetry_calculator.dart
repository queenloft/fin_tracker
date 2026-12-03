import 'dart:math' as math;
import '../config/fleet_config.dart';

/// Pure telemetry math & classification helpers (unit-tested).
class TelemetryCalculator {
  static const double _earthRadiusKm = 6371.0;

  /// Haversine distance in kilometers between two coordinates.
  static double haversineKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    final dLat = _degToRad(lat2 - lat1);
    final dLng = _degToRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// Validates whether coordinates are physically plausible and not (0,0).
  static bool isValidCoordinate(double lat, double lng) {
    if (lat == 0.0 && lng == 0.0) return false;
    return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0;
  }

  /// Calculates accepted distance delta in km between two consecutive points.
  /// Filters out poor-accuracy GPS drift, mock locations, and unrealistic jumps.
  static double computeAcceptedDistanceKm({
    required double prevLat,
    required double prevLng,
    required DateTime prevTime,
    required double nextLat,
    required double nextLng,
    required DateTime nextTime,
    required double accuracyMeters,
    bool isMocked = false,
  }) {
    if (isMocked) return 0.0;
    if (!isValidCoordinate(prevLat, prevLng) || !isValidCoordinate(nextLat, nextLng)) {
      return 0.0;
    }
    if (accuracyMeters > FleetConfig.maxAccuracyForDistanceM) {
      return 0.0;
    }

    final distKm = haversineKm(prevLat, prevLng, nextLat, nextLng);
    final distMeters = distKm * 1000.0;
    if (distMeters < FleetConfig.minDistanceStepM) {
      return 0.0;
    }

    final elapsedSec = nextTime.difference(prevTime).inSeconds;
    if (elapsedSec <= 0) return 0.0;

    final impliedSpeedKmh = distKm / (elapsedSec / 3600.0);
    if (impliedSpeedKmh > FleetConfig.maxPlausibleSpeedKmh) {
      return 0.0;
    }

    return distKm;
  }

  /// Classifies raw point status ('moving' | 'idle' | 'parked') based on speed & stationary duration.
  static String classifyStatus({
    required double speedKmh,
    required int stationarySeconds,
  }) {
    if (speedKmh >= FleetConfig.movingSpeedThresholdKmh) {
      return 'moving';
    }
    if (stationarySeconds >= FleetConfig.parkedThresholdSec) {
      return 'parked';
    }
    return 'idle';
  }

  /// Adaptive upload interval in seconds (12s when moving, 45s when idle/parked).
  static int adaptiveIntervalSeconds(double speedKmh) {
    return speedKmh >= FleetConfig.movingSpeedThresholdKmh
        ? FleetConfig.movingUploadIntervalSec
        : FleetConfig.idleUploadIntervalSec;
  }
}
