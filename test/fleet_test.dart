import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fin_tracker/fleet/core/config/fleet_config.dart';
import 'package:fin_tracker/fleet/core/services/telemetry_calculator.dart';
import 'package:fin_tracker/fleet/domain/models/fleet_expense.dart';
import 'package:fin_tracker/fleet/domain/models/vehicle_model.dart';
import 'package:fin_tracker/fleet/presentation/screens/auth/login_screen.dart';

void main() {
  group('TelemetryCalculator Tests', () {
    test('Calculates accurate Haversine distance between Chennai and Vellore', () {
      // Chennai (13.0827, 80.2707) -> Vellore (12.9165, 79.1325) ~ 124.7 km
      final km = TelemetryCalculator.haversineKm(
        13.0827,
        80.2707,
        12.9165,
        79.1325,
      );
      expect(km, greaterThan(118.0));
      expect(km, lessThan(132.0));
    });

    test('Rejects poor accuracy (>40m), mocked GPS, and unrealistic spikes', () {
      final t1 = DateTime(2026, 12, 3, 10, 0, 0);
      final t2 = DateTime(2026, 12, 3, 10, 0, 12);

      // Poor accuracy rejected
      expect(
        TelemetryCalculator.computeAcceptedDistanceKm(
          prevLat: 13.0827,
          prevLng: 80.2707,
          prevTime: t1,
          nextLat: 13.0837,
          nextLng: 80.2707,
          nextTime: t2,
          accuracyMeters: 65.0,
        ),
        equals(0.0),
      );

      // Mocked GPS rejected
      expect(
        TelemetryCalculator.computeAcceptedDistanceKm(
          prevLat: 13.0827,
          prevLng: 80.2707,
          prevTime: t1,
          nextLat: 13.0837,
          nextLng: 80.2707,
          nextTime: t2,
          accuracyMeters: 8.0,
          isMocked: true,
        ),
        equals(0.0),
      );

      // Unrealistic jump (>150 km/h in 12s) rejected
      expect(
        TelemetryCalculator.computeAcceptedDistanceKm(
          prevLat: 13.0827,
          prevLng: 80.2707,
          prevTime: t1,
          nextLat: 13.2000,
          nextLng: 80.2707,
          nextTime: t2,
          accuracyMeters: 10.0,
        ),
        equals(0.0),
      );

      // Valid ~111m movement in 12s (~33 km/h) accepted
      final validKm = TelemetryCalculator.computeAcceptedDistanceKm(
        prevLat: 13.0827,
        prevLng: 80.2707,
        prevTime: t1,
        nextLat: 13.0837,
        nextLng: 80.2707,
        nextTime: t2,
        accuracyMeters: 10.0,
      );
      expect(validKm, closeTo(0.111, 0.02));
    });

    test('Classifies moving, idle, parked, and adaptive upload intervals', () {
      expect(
        TelemetryCalculator.classifyStatus(speedKmh: 42, stationarySeconds: 0),
        equals('moving'),
      );
      expect(
        TelemetryCalculator.classifyStatus(speedKmh: 2, stationarySeconds: 60),
        equals('idle'),
      );
      expect(
        TelemetryCalculator.classifyStatus(speedKmh: 0, stationarySeconds: 360),
        equals('parked'),
      );

      expect(TelemetryCalculator.adaptiveIntervalSeconds(45), equals(12));
      expect(TelemetryCalculator.adaptiveIntervalSeconds(0), equals(45));
    });
  });

  group('VehicleModel & Expense Tests', () {
    test('Detects offline status when last GPS fix is older than threshold', () {
      final stale = VehicleModel(
        id: 'lorry_1',
        registrationNumber: 'TN-09-AB-1001',
        model: 'Tata Prima',
        activeTripId: 'trip_1',
        rawStatus: VehicleStatus.moving,
        lastLocation: VehicleLastLocation(
          latitude: 13.08,
          longitude: 80.27,
          speedKmh: 50,
          accuracy: 8,
          timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      );

      expect(stale.isGpsStale, isTrue);
      expect(stale.effectiveStatus, equals(VehicleStatus.offline));
    });

    test('FleetConfig seeds 3 initial lorries and Expense labels resolve', () {
      expect(FleetConfig.seedDrivers.length, equals(3));
      expect(FleetExpense.labelForCategory('fuel'), equals('Diesel / Fuel'));
      expect(FleetExpense.labelForCategory('driver_bata'), equals('Driver Bata'));
    });
  });

  group('FleetLoginScreen Widget Tests', () {
    testWidgets('Displays Owner and all 3 Driver login details clearly for Machan',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: FleetLoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MACHAN FLEET'), findsOneWidget);
      expect(find.text('Machan All Login Details'), findsOneWidget);
      expect(find.text(FleetConfig.defaultOwnerEmail), findsOneWidget);
      expect(find.textContaining('TN-09-AB-1001'), findsOneWidget);
      expect(find.textContaining('TN-09-CD-2002'), findsOneWidget);
      expect(find.textContaining('TN-09-EF-3003'), findsOneWidget);

      // Verify one-tap "Use Owner Login Details" populates the email field
      final useOwnerBtn = find.text('Use Owner Login Details');
      await tester.ensureVisible(useOwnerBtn);
      await tester.tap(useOwnerBtn);
      await tester.pumpAndSettle();

      expect(find.text(FleetConfig.defaultOwnerEmail), findsNWidgets(2));
    });
  });
}
