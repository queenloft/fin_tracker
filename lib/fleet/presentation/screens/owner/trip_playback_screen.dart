import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/location_point.dart';
import '../../../domain/models/trip_model.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';

class TripPlaybackScreen extends ConsumerStatefulWidget {
  final TripModel trip;

  const TripPlaybackScreen({super.key, required this.trip});

  @override
  ConsumerState<TripPlaybackScreen> createState() => _TripPlaybackScreenState();
}

class _TripPlaybackScreenState extends ConsumerState<TripPlaybackScreen> {
  List<LocationPoint> _points = [];
  bool _loading = true;
  int _playIndex = 0;
  bool _playing = false;
  int _speedMultiplier = 1;
  Timer? _timer;
  GoogleMapController? _mapCtrl;

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    try {
      final pts = await ref
          .read(tripRepositoryProvider)
          .fetchTripRoutePoints(widget.trip.id);
      if (mounted) {
        setState(() {
          _points = pts;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _togglePlay() {
    if (_points.isEmpty) return;
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
    } else {
      if (_playIndex >= _points.length - 1) _playIndex = 0;
      setState(() => _playing = true);
      final intervalMs = (700 / _speedMultiplier).round().clamp(120, 700);
      _timer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
        if (!mounted) return;
        if (_playIndex >= _points.length - 1) {
          _timer?.cancel();
          setState(() => _playing = false);
          return;
        }
        setState(() => _playIndex++);
        final pt = _points[_playIndex];
        _mapCtrl?.animateCamera(
          CameraUpdate.newLatLng(LatLng(pt.latitude, pt.longitude)),
        );
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final fmt = DateFormat('dd MMM, hh:mm:ss a');

    return Scaffold(
      appBar: AppBar(
        title: Text('${trip.vehicleRegNo} Route Playback'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _points.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.route_outlined,
                            size: 60, color: FleetTheme.navyLight),
                        const SizedBox(height: 12),
                        const Text(
                          'No GPS route points recorded for this trip',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Distance: ${trip.distanceKm.toStringAsFixed(1)} km • Duration: ${formatDurationShort(trip.duration)}',
                          style: const TextStyle(color: FleetTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: GoogleMap(
                        initialCameraPosition: CameraPosition(
                          target: LatLng(
                            _points.first.latitude,
                            _points.first.longitude,
                          ),
                          zoom: 14,
                        ),
                        onMapCreated: (c) => _mapCtrl = c,
                        polylines: {
                          Polyline(
                            polylineId: const PolylineId('trip_route'),
                            color: FleetTheme.navyDark,
                            width: 5,
                            points: _points
                                .map((p) => LatLng(p.latitude, p.longitude))
                                .toList(),
                          ),
                        },
                        markers: {
                          Marker(
                            markerId: const MarkerId('start'),
                            position: LatLng(
                                _points.first.latitude, _points.first.longitude),
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                                BitmapDescriptor.hueGreen),
                            infoWindow: const InfoWindow(title: 'Trip Start'),
                          ),
                          Marker(
                            markerId: const MarkerId('end'),
                            position: LatLng(
                                _points.last.latitude, _points.last.longitude),
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                                BitmapDescriptor.hueRed),
                            infoWindow: const InfoWindow(title: 'Trip End'),
                          ),
                          Marker(
                            markerId: const MarkerId('playback'),
                            position: LatLng(_points[_playIndex].latitude,
                                _points[_playIndex].longitude),
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                                BitmapDescriptor.hueAzure),
                            infoWindow: InfoWindow(
                              title:
                                  '${_points[_playIndex].speedKmh.toStringAsFixed(0)} km/h',
                              snippet:
                                  fmt.format(_points[_playIndex].recordedAt),
                            ),
                          ),
                        },
                      ),
                    ),
                    Container(
                      color: FleetTheme.pureWhite,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Speed: ${_points[_playIndex].speedKmh.toStringAsFixed(0)} km/h (${_points[_playIndex].statusAtPoint.toUpperCase()})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800),
                              ),
                              Text(
                                fmt.format(_points[_playIndex].recordedAt),
                                style: const TextStyle(
                                    fontSize: 12, color: FleetTheme.textMuted),
                              ),
                            ],
                          ),
                          Slider(
                            value: _playIndex.toDouble(),
                            min: 0,
                            max: (_points.length - 1).toDouble().clamp(1, 1e9),
                            onChanged: (v) {
                              setState(() => _playIndex = v.round());
                            },
                          ),
                          Row(
                            children: [
                              ElevatedButton.icon(
                                onPressed: _togglePlay,
                                icon: Icon(_playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded),
                                label: Text(_playing ? 'Pause' : 'Play Route'),
                              ),
                              const SizedBox(width: 10),
                              ChoiceChip(
                                label: Text('${_speedMultiplier}x'),
                                selected: true,
                                onSelected: (_) {
                                  setState(() {
                                    _speedMultiplier = _speedMultiplier == 1
                                        ? 2
                                        : (_speedMultiplier == 2 ? 5 : 1);
                                  });
                                },
                              ),
                              const Spacer(),
                              Text(
                                '${trip.distanceKm.toStringAsFixed(1)} km',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: FleetTheme.greenMoving),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}
