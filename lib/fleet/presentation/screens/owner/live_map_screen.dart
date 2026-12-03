import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/vehicle_model.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/status_badge.dart';
import 'vehicle_details_screen.dart';

class LiveFleetMapScreen extends ConsumerStatefulWidget {
  final String? focusVehicleId;

  const LiveFleetMapScreen({super.key, this.focusVehicleId});

  @override
  ConsumerState<LiveFleetMapScreen> createState() => _LiveFleetMapScreenState();
}

class _LiveFleetMapScreenState extends ConsumerState<LiveFleetMapScreen> {
  GoogleMapController? _mapController;
  String? _selectedVehicleId;

  @override
  void initState() {
    super.initState();
    _selectedVehicleId = widget.focusVehicleId;
  }

  @override
  void didUpdateWidget(covariant LiveFleetMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusVehicleId != null &&
        widget.focusVehicleId != oldWidget.focusVehicleId) {
      _selectedVehicleId = widget.focusVehicleId;
    }
  }

  double _markerHue(VehicleStatus status) {
    switch (status) {
      case VehicleStatus.moving:
        return BitmapDescriptor.hueGreen;
      case VehicleStatus.idle:
        return BitmapDescriptor.hueYellow;
      case VehicleStatus.parked:
        return BitmapDescriptor.hueAzure;
      case VehicleStatus.offline:
        return BitmapDescriptor.hueRed;
    }
  }

  void _focusVehicle(VehicleModel v) {
    setState(() => _selectedVehicleId = v.id);
    if (v.lastLocation != null && _mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(v.lastLocation!.latitude, v.lastLocation!.longitude),
          15,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(vehiclesStreamProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Live Fleet Map')),
      body: vehiclesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Map stream error: $e')),
        data: (vehicles) {
          final located = vehicles.where((v) => v.lastLocation != null).toList();
          final selected = vehicles.cast<VehicleModel?>().firstWhere(
                (v) => v?.id == _selectedVehicleId,
                orElse: () => located.isNotEmpty
                    ? located.first
                    : (vehicles.isNotEmpty ? vehicles.first : null),
              );

          final markers = located.map((v) {
            final loc = v.lastLocation!;
            final status = v.effectiveStatus;
            return Marker(
              markerId: MarkerId(v.id),
              position: LatLng(loc.latitude, loc.longitude),
              icon: BitmapDescriptor.defaultMarkerWithHue(_markerHue(status)),
              rotation: loc.heading,
              infoWindow: InfoWindow(
                title: '${v.registrationNumber} (${StatusBadge.labelFor(status)})',
                snippet:
                    '${v.currentSpeedKmh.toStringAsFixed(0)} km/h • ${v.currentDriverName ?? 'Unassigned'}',
              ),
              onTap: () => setState(() => _selectedVehicleId = v.id),
            );
          }).toSet();

          return Stack(
            children: [
              if (located.isEmpty)
                Container(
                  color: FleetTheme.offWhite,
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.gps_off_rounded,
                            size: 64, color: FleetTheme.navyLight),
                        const SizedBox(height: 14),
                        const Text(
                          'Waiting for Live GPS Signal',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: FleetTheme.textDark),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No lorry has started an active GPS trip yet. Coordinates are never simulated—ask a driver to tap "Start Trip" in the Driver module.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: FleetTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                )
              else
                GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: LatLng(
                      (selected?.lastLocation ?? located.first.lastLocation!)
                          .latitude,
                      (selected?.lastLocation ?? located.first.lastLocation!)
                          .longitude,
                    ),
                    zoom: 13,
                  ),
                  markers: markers,
                  myLocationButtonEnabled: false,
                  onMapCreated: (c) => _mapController = c,
                ),

              // Top Lorry Selector Chips
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: vehicles.map((v) {
                      final isSel = selected?.id == v.id;
                      final statusColor =
                          StatusBadge.colorFor(v.effectiveStatus);
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          backgroundColor: isSel
                              ? FleetTheme.navyDark
                              : FleetTheme.pureWhite,
                          side: BorderSide(
                            color: isSel ? statusColor : FleetTheme.borderSlate,
                            width: isSel ? 1.8 : 1,
                          ),
                          avatar: CircleAvatar(
                            backgroundColor: statusColor,
                            radius: 6,
                          ),
                          label: Text(
                            v.registrationNumber,
                            style: TextStyle(
                              color: isSel
                                  ? FleetTheme.pureWhite
                                  : FleetTheme.textDark,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          onPressed: () => _focusVehicle(v),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              // Bottom Selected Lorry Card
              if (selected != null)
                Positioned(
                  bottom: 16,
                  left: 16,
                  right: 16,
                  child: Card(
                    elevation: 6,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${selected.registrationNumber} • ${selected.model}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800, fontSize: 15),
                                ),
                              ),
                              StatusBadge(status: selected.effectiveStatus),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Speed: ${selected.currentSpeedKmh.toStringAsFixed(0)} km/h',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                'Driver: ${selected.currentDriverName ?? 'None'}',
                                style: const TextStyle(
                                    color: FleetTheme.textMuted, fontSize: 12),
                              ),
                              Text(
                                formatRelativeTime(
                                    selected.lastLocation?.timestamp),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected.isGpsStale
                                      ? FleetTheme.redOffline
                                      : FleetTheme.greenMoving,
                                ),
                              ),
                            ],
                          ),
                          if (selected.lastLocation?.hasPoorAccuracy ?? false)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'Warning: Poor GPS accuracy (>50m) reported',
                                style: TextStyle(
                                    color: FleetTheme.amberIdle, fontSize: 11),
                              ),
                            ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if ((selected.currentDriverMobile ?? '')
                                  .isNotEmpty)
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    final uri = Uri(
                                        scheme: 'tel',
                                        path: selected.currentDriverMobile);
                                    if (await canLaunchUrl(uri)) {
                                      await launchUrl(uri);
                                    }
                                  },
                                  icon: const Icon(Icons.call, size: 16),
                                  label: const Text('Call'),
                                ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => VehicleDetailsScreen(
                                          vehicleId: selected.id),
                                    ),
                                  ),
                                  child: const Text('View Vehicle Details'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
