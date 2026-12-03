import 'dart:async';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../firebase_options.dart';
import '../../domain/models/location_point.dart';
import '../config/fleet_config.dart';
import '../storage/local_gps_queue.dart';
import '../storage/session_preferences.dart';
import 'telemetry_calculator.dart';

@pragma('vm:entry-point')
Future<bool> onFleetIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  return true;
}

@pragma('vm:entry-point')
void onFleetGpsStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  WidgetsFlutterBinding.ensureInitialized();

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('Fleet BG Firebase init note: $e');
  }

  final prefs = await SharedPreferences.getInstance();
  final db = FirebaseFirestore.instance;

  if (service is AndroidServiceInstance) {
    service.on('setAsForeground').listen((_) => service.setAsForegroundService());
    service.on('setAsBackground').listen((_) => service.setAsBackgroundService());
  }

  StreamSubscription<Position>? posSub;
  StreamSubscription<List<ConnectivityResult>>? connSub;
  Timer? adaptiveTimer;
  DateTime? lastUploadAt;
  Position? latestPosition;
  bool isFlushing = false;

  Future<void> flushQueue() async {
    if (isFlushing) return;
    isFlushing = true;
    try {
      final connectivity = await Connectivity().checkConnectivity();
      final online = connectivity.any((c) => c != ConnectivityResult.none);
      if (!online) return;

      while (true) {
        final batchPoints = await LocalGpsQueue.instance.peekBatch(limit: 30);
        if (batchPoints.isEmpty) break;

        final writeBatch = db.batch();
        for (final pt in batchPoints) {
          final docRef =
              db.collection(FleetConfig.colLocations).doc(pt.firestoreDocId);
          writeBatch.set(docRef, pt.toFirestore(), SetOptions(merge: true));
        }

        await writeBatch.commit();
        final ids = batchPoints
            .map((p) => p.localId)
            .whereType<int>()
            .toList();
        await LocalGpsQueue.instance.deleteByIds(ids);
      }
    } catch (e) {
      debugPrint('Queue flush deferred (offline/retry): $e');
    } finally {
      isFlushing = false;
    }
  }

  Future<void> processPosition(Position pos) async {
    await prefs.reload();
    final tripId = prefs.getString(SessionPreferences.kActiveTripId) ?? '';
    final vehicleId = prefs.getString(SessionPreferences.kActiveVehicleId) ?? '';
    final vehicleReg = prefs.getString(SessionPreferences.kActiveVehicleReg) ?? '';
    final driverId = prefs.getString(SessionPreferences.kActiveDriverId) ?? '';
    final driverName = prefs.getString(SessionPreferences.kActiveDriverName) ?? '';
    final overspeedLimit = prefs.getDouble(SessionPreferences.kOverspeedLimit) ??
        FleetConfig.defaultOverspeedLimitKmh;

    if (tripId.isEmpty || vehicleId.isEmpty || driverId.isEmpty) return;

    if (!TelemetryCalculator.isValidCoordinate(pos.latitude, pos.longitude)) {
      await prefs.setString(SessionPreferences.kLastGpsStatus, 'Invalid GPS');
      return;
    }

    final now = DateTime.now();
    final rawSpeedKmh = pos.speed.isNaN || pos.speed < 0 ? 0.0 : pos.speed * 3.6;
    final speedKmh = rawSpeedKmh < 1.0 ? 0.0 : rawSpeedKmh;

    // Track stationary duration for idle vs parked classification
    int? stationarySinceMs = prefs.getInt(SessionPreferences.kStationarySinceMs);
    if (speedKmh >= FleetConfig.movingSpeedThresholdKmh) {
      stationarySinceMs = null;
      await prefs.remove(SessionPreferences.kStationarySinceMs);
    } else {
      stationarySinceMs ??= now.millisecondsSinceEpoch;
      await prefs.setInt(SessionPreferences.kStationarySinceMs, stationarySinceMs);
    }

    final stationarySec = stationarySinceMs == null
        ? 0
        : now.difference(DateTime.fromMillisecondsSinceEpoch(stationarySinceMs)).inSeconds;

    final statusAtPoint = TelemetryCalculator.classifyStatus(
      speedKmh: speedKmh,
      stationarySeconds: stationarySec,
    );

    // Distance calculation with accuracy & spike protection
    double distanceKm = prefs.getDouble(SessionPreferences.kTripDistanceKm) ?? 0.0;
    double maxSpeed = prefs.getDouble(SessionPreferences.kTripMaxSpeed) ?? 0.0;
    final prevLat = prefs.getDouble(SessionPreferences.kTripLastLat);
    final prevLng = prefs.getDouble(SessionPreferences.kTripLastLng);
    final prevTimeMs = prefs.getInt(SessionPreferences.kTripLastTimeMs);

    if (prevLat != null && prevLng != null && prevTimeMs != null) {
      final delta = TelemetryCalculator.computeAcceptedDistanceKm(
        prevLat: prevLat,
        prevLng: prevLng,
        prevTime: DateTime.fromMillisecondsSinceEpoch(prevTimeMs),
        nextLat: pos.latitude,
        nextLng: pos.longitude,
        nextTime: now,
        accuracyMeters: pos.accuracy,
        isMocked: pos.isMocked,
      );
      distanceKm += delta;
    }

    if (speedKmh > maxSpeed && !pos.isMocked && pos.accuracy <= 60) {
      maxSpeed = speedKmh;
    }

    if (pos.accuracy <= FleetConfig.maxAccuracyForDistanceM && !pos.isMocked) {
      await prefs.setDouble(SessionPreferences.kTripLastLat, pos.latitude);
      await prefs.setDouble(SessionPreferences.kTripLastLng, pos.longitude);
      await prefs.setInt(
          SessionPreferences.kTripLastTimeMs, now.millisecondsSinceEpoch);
    }

    await prefs.setDouble(SessionPreferences.kTripDistanceKm, distanceKm);
    await prefs.setDouble(SessionPreferences.kTripMaxSpeed, maxSpeed);
    await prefs.setDouble(SessionPreferences.kLastSpeedKmh, speedKmh);
    await prefs.setDouble(SessionPreferences.kLastAccuracyM, pos.accuracy);

    final gpsQuality = pos.isMocked
        ? 'Mocked GPS Ignored'
        : (pos.accuracy > 50 ? 'Poor Accuracy (${pos.accuracy.toStringAsFixed(0)}m)' : 'Good');
    await prefs.setString(SessionPreferences.kLastGpsStatus, gpsQuality);

    // Adaptive interval check: 12s when moving, 45s when idle/parked
    final requiredIntervalSec = TelemetryCalculator.adaptiveIntervalSeconds(speedKmh);
    final shouldUploadNow = lastUploadAt == null ||
        now.difference(lastUploadAt!).inSeconds >= requiredIntervalSec;

    if (shouldUploadNow) {
      lastUploadAt = now;
      final point = LocationPoint(
        vehicleId: vehicleId,
        tripId: tripId,
        driverId: driverId,
        latitude: pos.latitude,
        longitude: pos.longitude,
        speedKmh: double.parse(speedKmh.toStringAsFixed(1)),
        accuracy: double.parse(pos.accuracy.toStringAsFixed(1)),
        heading: pos.heading.isNaN ? 0.0 : pos.heading,
        isMocked: pos.isMocked,
        statusAtPoint: statusAtPoint,
        recordedAt: now,
      );

      // 1. Always enqueue to SQLite first so nothing is lost offline
      await LocalGpsQueue.instance.enqueue(point);

      // 2. Try syncing batch + live vehicle/trip summary
      await flushQueue();

      try {
        await db.collection(FleetConfig.colVehicles).doc(vehicleId).set({
          'status': statusAtPoint,
          'parkedSince': stationarySinceMs != null
              ? Timestamp.fromMillisecondsSinceEpoch(stationarySinceMs)
              : null,
          'lastUpdatedAt': Timestamp.fromDate(now),
          'lastLocation': {
            'latitude': pos.latitude,
            'longitude': pos.longitude,
            'speedKmh': double.parse(speedKmh.toStringAsFixed(1)),
            'accuracy': double.parse(pos.accuracy.toStringAsFixed(1)),
            'heading': pos.heading.isNaN ? 0.0 : pos.heading,
            'isMocked': pos.isMocked,
            'timestamp': Timestamp.fromDate(now),
          },
        }, SetOptions(merge: true));

        await db.collection(FleetConfig.colTrips).doc(tripId).set({
          'distanceKm': double.parse(distanceKm.toStringAsFixed(2)),
          'maxSpeedKmh': double.parse(maxSpeed.toStringAsFixed(1)),
        }, SetOptions(merge: true));

        // Overspeed alert (throttled to max 1 per 2 minutes)
        if (speedKmh > overspeedLimit && !pos.isMocked) {
          final lastAlertMs =
              prefs.getInt(SessionPreferences.kLastOverspeedAlertMs) ?? 0;
          if (now.millisecondsSinceEpoch - lastAlertMs > 120000) {
            await prefs.setInt(
                SessionPreferences.kLastOverspeedAlertMs, now.millisecondsSinceEpoch);
            await db.collection(FleetConfig.colAlerts).add({
              'type': 'overspeed',
              'severity': 'critical',
              'vehicleId': vehicleId,
              'vehicleRegNo': vehicleReg,
              'driverId': driverId,
              'driverName': driverName,
              'tripId': tripId,
              'message':
                  '$vehicleReg overspeeding at ${speedKmh.toStringAsFixed(0)} km/h (limit ${overspeedLimit.toStringAsFixed(0)} km/h)',
              'isRead': false,
              'createdAt': Timestamp.fromDate(now),
            });
          }
        }
      } catch (e) {
        debugPrint('Live summary update offline, queued in SQLite: $e');
      }
    }

    final queuedCount = await LocalGpsQueue.instance.pendingCount(tripId: tripId);

    if (service is AndroidServiceInstance) {
      service.setForegroundNotificationInfo(
        title: 'Machan Fleet • $vehicleReg',
        content:
            '${speedKmh.toStringAsFixed(0)} km/h • ${distanceKm.toStringAsFixed(2)} km • Queue: $queuedCount',
      );
    }

    service.invoke('telemetryUpdate', {
      'speedKmh': speedKmh,
      'distanceKm': distanceKm,
      'maxSpeedKmh': maxSpeed,
      'accuracy': pos.accuracy,
      'gpsStatus': gpsQuality,
      'vehicleStatus': statusAtPoint,
      'queuedCount': queuedCount,
      'latitude': pos.latitude,
      'longitude': pos.longitude,
    });
  }

  service.on('stopService').listen((_) async {
    await posSub?.cancel();
    await connSub?.cancel();
    adaptiveTimer?.cancel();
    await flushQueue();
    service.stopSelf();
  });

  service.on('flushNow').listen((_) async {
    await flushQueue();
  });

  // Connectivity listener to flush SQLite offline queue immediately when internet returns
  connSub = Connectivity().onConnectivityChanged.listen((results) async {
    if (results.any((r) => r != ConnectivityResult.none)) {
      await flushQueue();
    }
  });

  // High-accuracy GPS stream
  posSub = Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 8,
    ),
  ).listen(
    (pos) {
      latestPosition = pos;
      processPosition(pos);
    },
    onError: (e) async {
      await prefs.setString(SessionPreferences.kLastGpsStatus, 'GPS Unavailable');
      service.invoke('telemetryUpdate', {'gpsStatus': 'GPS Unavailable'});
    },
  );

  // Adaptive heartbeat timer so idle/parked updates still fire even when stationary
  adaptiveTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        await prefs.setString(SessionPreferences.kLastGpsStatus, 'GPS Disabled');
        service.invoke('telemetryUpdate', {'gpsStatus': 'GPS Disabled'});
        return;
      }
      final pos = latestPosition ??
          await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 10),
          );
      latestPosition = pos;
      await processPosition(pos);
    } catch (e) {
      debugPrint('Adaptive GPS tick skipped: $e');
    }
  });
}

class BackgroundGpsService {
  static final BackgroundGpsService instance = BackgroundGpsService._();
  BackgroundGpsService._();

  static const String notificationChannelId = 'machan_fleet_gps_fg';
  static const int notificationId = 901;
  bool _configured = false;

  Future<void> initialize() async {
    if (_configured) return;
    final service = FlutterBackgroundService();

    const channel = AndroidNotificationChannel(
      notificationChannelId,
      'Machan Fleet Trip Tracking',
      description: 'Persistent GPS tracking while a lorry trip is active',
      importance: Importance.low,
    );

    final plugin = FlutterLocalNotificationsPlugin();
    await plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onFleetGpsStart,
        autoStart: false,
        isForegroundMode: true,
        notificationChannelId: notificationChannelId,
        initialNotificationTitle: 'Machan Fleet Tracking',
        initialNotificationContent: 'Active trip GPS service ready',
        foregroundServiceNotificationId: notificationId,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onFleetGpsStart,
        onBackground: onFleetIosBackground,
      ),
    );
    _configured = true;
  }

  Future<bool> ensureLocationPermissions() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    var fg = await Permission.locationWhenInUse.status;
    if (!fg.isGranted) {
      fg = await Permission.locationWhenInUse.request();
    }
    if (!fg.isGranted) return false;

    final bg = await Permission.locationAlways.status;
    if (!bg.isGranted) {
      await Permission.locationAlways.request();
    }

    await Permission.notification.request();
    return await Permission.locationWhenInUse.isGranted;
  }

  Future<void> startTripTracking({
    required String tripId,
    required String vehicleId,
    required String vehicleRegNo,
    required String driverId,
    required String driverName,
    required double overspeedLimitKmh,
  }) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SessionPreferences.kActiveTripId, tripId);
    await prefs.setString(SessionPreferences.kActiveVehicleId, vehicleId);
    await prefs.setString(SessionPreferences.kActiveVehicleReg, vehicleRegNo);
    await prefs.setString(SessionPreferences.kActiveDriverId, driverId);
    await prefs.setString(SessionPreferences.kActiveDriverName, driverName);
    await prefs.setDouble(SessionPreferences.kOverspeedLimit, overspeedLimitKmh);
    await prefs.setDouble(SessionPreferences.kTripDistanceKm, 0.0);
    await prefs.setDouble(SessionPreferences.kTripMaxSpeed, 0.0);
    await prefs.remove(SessionPreferences.kTripLastLat);
    await prefs.remove(SessionPreferences.kTripLastLng);
    await prefs.remove(SessionPreferences.kTripLastTimeMs);
    await prefs.remove(SessionPreferences.kStationarySinceMs);

    final service = FlutterBackgroundService();
    if (!await service.isRunning()) {
      await service.startService();
    }
  }

  Future<Map<String, double>> stopTripTracking() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final distanceKm =
        prefs.getDouble(SessionPreferences.kTripDistanceKm) ?? 0.0;
    final maxSpeedKmh =
        prefs.getDouble(SessionPreferences.kTripMaxSpeed) ?? 0.0;

    final service = FlutterBackgroundService();
    if (await service.isRunning()) {
      service.invoke('flushNow');
      service.invoke('stopService');
    }

    await prefs.remove(SessionPreferences.kActiveTripId);
    await prefs.remove(SessionPreferences.kActiveVehicleId);
    await prefs.remove(SessionPreferences.kActiveVehicleReg);
    await prefs.remove(SessionPreferences.kActiveDriverId);
    await prefs.remove(SessionPreferences.kActiveDriverName);
    await prefs.remove(SessionPreferences.kStationarySinceMs);

    return {
      'distanceKm': distanceKm,
      'maxSpeedKmh': maxSpeedKmh,
    };
  }

  Future<void> flushOfflineQueueNow() async {
    final service = FlutterBackgroundService();
    if (await service.isRunning()) {
      service.invoke('flushNow');
      return;
    }

    final db = FirebaseFirestore.instance;
    while (true) {
      final batchPoints = await LocalGpsQueue.instance.peekBatch(limit: 30);
      if (batchPoints.isEmpty) break;
      final writeBatch = db.batch();
      for (final pt in batchPoints) {
        writeBatch.set(
          db.collection(FleetConfig.colLocations).doc(pt.firestoreDocId),
          pt.toFirestore(),
          SetOptions(merge: true),
        );
      }
      await writeBatch.commit();
      await LocalGpsQueue.instance.deleteByIds(
        batchPoints.map((e) => e.localId).whereType<int>().toList(),
      );
    }
  }
}
