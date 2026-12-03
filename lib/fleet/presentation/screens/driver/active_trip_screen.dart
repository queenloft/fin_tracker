import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../app/fleet_theme.dart';
import '../../../core/services/background_gps_service.dart';
import '../../../core/storage/local_gps_queue.dart';
import '../../../core/storage/session_preferences.dart';
import '../../../domain/models/fleet_expense.dart';
import '../../../domain/models/fleet_user.dart';
import '../../../domain/models/trip_model.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';

class ActiveTripScreen extends ConsumerStatefulWidget {
  final FleetUser fleetUser;

  const ActiveTripScreen({super.key, required this.fleetUser});

  @override
  ConsumerState<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends ConsumerState<ActiveTripScreen> {
  double _liveSpeed = 0;
  double _liveDistance = 0;
  double _liveAccuracy = 0;
  String _gpsStatus = 'Initializing';
  int _queuedCount = 0;
  Timer? _clockTimer;
  StreamSubscription? _bgSub;
  bool _ending = false;

  @override
  void initState() {
    super.initState();
    _loadLocalTelemetry();
    _clockTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) _loadLocalTelemetry();
    });
    _bgSub = FlutterBackgroundService().on('telemetryUpdate').listen((data) {
      if (!mounted || data == null) return;
      setState(() {
        _liveSpeed = (data['speedKmh'] as num?)?.toDouble() ?? _liveSpeed;
        _liveDistance =
            (data['distanceKm'] as num?)?.toDouble() ?? _liveDistance;
        _liveAccuracy = (data['accuracy'] as num?)?.toDouble() ?? _liveAccuracy;
        _gpsStatus = (data['gpsStatus'] as String?) ?? _gpsStatus;
        _queuedCount = (data['queuedCount'] as int?) ?? _queuedCount;
      });
    });
  }

  Future<void> _loadLocalTelemetry() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final q = await LocalGpsQueue.instance.pendingCount();
    if (!mounted) return;
    setState(() {
      _liveSpeed = prefs.getDouble(SessionPreferences.kLastSpeedKmh) ?? _liveSpeed;
      _liveDistance =
          prefs.getDouble(SessionPreferences.kTripDistanceKm) ?? _liveDistance;
      _liveAccuracy =
          prefs.getDouble(SessionPreferences.kLastAccuracyM) ?? _liveAccuracy;
      _gpsStatus =
          prefs.getString(SessionPreferences.kLastGpsStatus) ?? 'Tracking Active';
      _queuedCount = q;
    });
  }

  Future<void> _endTrip(TripModel trip) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Active Trip?'),
        content: Text(
          'This will stop background GPS tracking and finalize the trip (${_liveDistance.toStringAsFixed(2)} km).',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Continue Trip')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: FleetTheme.redOffline),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End Trip'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _ending = true);
    try {
      final stats = await BackgroundGpsService.instance.stopTripTracking();
      Position? endPos;
      try {
        endPos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 6),
        );
      } catch (_) {}

      final dist =
          (stats['distanceKm'] ?? 0) > trip.distanceKm ? stats['distanceKm']! : trip.distanceKm;
      final maxSpd =
          (stats['maxSpeedKmh'] ?? 0) > trip.maxSpeedKmh ? stats['maxSpeedKmh']! : trip.maxSpeedKmh;

      await ref.read(tripRepositoryProvider).endTrip(
            tripId: trip.id,
            vehicleId: trip.vehicleId,
            finalDistanceKm: dist,
            maxSpeedKmh: maxSpd,
            endLat: endPos?.latitude,
            endLng: endPos?.longitude,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error ending trip: $e'),
              backgroundColor: FleetTheme.redOffline),
        );
      }
    } finally {
      if (mounted) setState(() => _ending = false);
    }
  }

  Future<void> _showQuickExpenseDialog(TripModel trip) async {
    String category = 'fuel';
    final amtCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Log Trip Expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'fuel', child: Text('Diesel / Fuel')),
                  DropdownMenuItem(value: 'toll', child: Text('Toll / FASTag')),
                  DropdownMenuItem(
                      value: 'driver_bata', child: Text('Driver Bata')),
                  DropdownMenuItem(
                      value: 'tyre', child: Text('Puncture / Tyre')),
                  DropdownMenuItem(
                      value: 'loading', child: Text('Loading / Unloading')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) => setDlg(() => category = v ?? 'fuel'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text) ?? 0;
                if (amt <= 0) return;
                await ref.read(expenseRepositoryProvider).addExpense(
                      FleetExpense(
                        id: '',
                        vehicleId: trip.vehicleId,
                        vehicleRegNo: trip.vehicleRegNo,
                        tripId: trip.id,
                        driverId: trip.driverId,
                        driverName: trip.driverName,
                        category: category,
                        amount: amt,
                        description: descCtrl.text.trim(),
                        expenseDate: DateTime.now(),
                        createdByRole: 'driver',
                        createdByName: widget.fleetUser.name,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _bgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vehicleId = widget.fleetUser.assignedVehicleId;
    if (vehicleId == null || vehicleId.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Active Trip')),
        body: const Center(child: Text('No assigned lorry.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Active Trip Tracking')),
      body: ref
          .watch(activeVehicleTripProvider((
            vehicleId: vehicleId,
            driverId: widget.fleetUser.driverId ?? '',
          )))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (trip) {
              if (trip == null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.directions_bus_outlined,
                            size: 64, color: FleetTheme.navyLight),
                        const SizedBox(height: 12),
                        const Text(
                          'No Active Trip',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Go to "My Lorry" tab and tap Start Trip when you begin driving.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: FleetTheme.textMuted),
                        ),
                        if (_queuedCount > 0) ...[
                          const SizedBox(height: 18),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await BackgroundGpsService.instance
                                  .flushOfflineQueueNow();
                              await _loadLocalTelemetry();
                            },
                            icon: const Icon(Icons.cloud_upload_outlined),
                            label: Text('Sync $_queuedCount Pending GPS Points'),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }

              final shownDist = _liveDistance > trip.distanceKm
                  ? _liveDistance
                  : trip.distanceKm;

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: FleetTheme.navyDark,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              trip.vehicleRegNo,
                              style: const TextStyle(
                                color: FleetTheme.pureWhite,
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: FleetTheme.greenMoving.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                'GPS TRACKING ON',
                                style: TextStyle(
                                  color: FleetTheme.greenMoving,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _bigMetric(
                                '${_liveSpeed.toStringAsFixed(0)} km/h',
                                'Current Speed'),
                            _bigMetric(
                                '${shownDist.toStringAsFixed(2)} km',
                                'Trip Distance'),
                            _bigMetric(formatDurationShort(trip.duration),
                                'Duration'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _statusRow('GPS Signal Status', _gpsStatus),
                          _statusRow('GPS Accuracy',
                              '${_liveAccuracy.toStringAsFixed(1)} meters'),
                          _statusRow('Offline Queue',
                              '$_queuedCount points waiting'),
                          const SizedBox(height: 8),
                          if (_queuedCount > 0)
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  await BackgroundGpsService.instance
                                      .flushOfflineQueueNow();
                                  await _loadLocalTelemetry();
                                },
                                icon: const Icon(Icons.sync),
                                label: const Text('Retry Sync Offline Queue'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => _showQuickExpenseDialog(trip),
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: const Text('Add Fuel / Toll / Bata Expense'),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _ending ? null : () => _endTrip(trip),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FleetTheme.redOffline,
                      foregroundColor: FleetTheme.pureWhite,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: Text(_ending ? 'ENDING TRIP...' : 'END TRIP'),
                  ),
                ],
              );
            },
          ),
    );
  }

  Widget _bigMetric(String val, String label) {
    return Column(
      children: [
        Text(
          val,
          style: const TextStyle(
            color: FleetTheme.greenMoving,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }

  Widget _statusRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: FleetTheme.textMuted)),
          Text(val, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
