import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/fleet_theme.dart';
import '../../domain/models/vehicle_model.dart';
import 'status_badge.dart';

class VehicleCard extends StatelessWidget {
  final VehicleModel vehicle;
  final VoidCallback onTap;
  final VoidCallback? onTrackMap;

  const VehicleCard({
    super.key,
    required this.vehicle,
    required this.onTap,
    this.onTrackMap,
  });

  Future<void> _callDriver(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = vehicle.effectiveStatus;
    final parkDur = vehicle.parkingDuration;
    final hasDriver = (vehicle.currentDriverName ?? '').isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: FleetTheme.navyDark,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_shipping_rounded,
                      color: FleetTheme.pureWhite,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vehicle.registrationNumber,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: FleetTheme.textDark,
                          ),
                        ),
                        Text(
                          '${vehicle.model} • ${vehicle.capacityTons.toStringAsFixed(0)}T',
                          style: const TextStyle(
                            fontSize: 12,
                            color: FleetTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: status),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: FleetTheme.offWhite,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _metric(
                      Icons.speed_rounded,
                      '${vehicle.currentSpeedKmh.toStringAsFixed(0)} km/h',
                      'Speed',
                      highlight: status == VehicleStatus.moving,
                    ),
                    _metric(
                      Icons.route_rounded,
                      '${vehicle.totalDistanceKm.toStringAsFixed(1)} km',
                      'Fleet Dist',
                    ),
                    _metric(
                      Icons.local_parking_rounded,
                      parkDur > Duration.zero
                          ? formatDurationShort(parkDur)
                          : '0m',
                      status == VehicleStatus.parked ? 'Parked' : 'Stop Time',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.person_outline,
                      size: 16, color: FleetTheme.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hasDriver
                          ? '${vehicle.currentDriverName} (${vehicle.currentDriverMobile ?? ''})'
                          : 'No driver assigned',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: FleetTheme.textDark,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if ((vehicle.currentDriverMobile ?? '').isNotEmpty)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.call,
                          size: 18, color: FleetTheme.greenMoving),
                      tooltip: 'Call Driver',
                      onPressed: () => _callDriver(vehicle.currentDriverMobile!),
                    ),
                  if (onTrackMap != null)
                    TextButton.icon(
                      onPressed: onTrackMap,
                      icon: const Icon(Icons.map_outlined, size: 16),
                      label: const Text('Map'),
                      style: TextButton.styleFrom(
                        foregroundColor: FleetTheme.navyDark,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    vehicle.lastLocation != null
                        ? 'Loc: ${vehicle.lastLocation!.latitude.toStringAsFixed(4)}, ${vehicle.lastLocation!.longitude.toStringAsFixed(4)}'
                        : 'Location: Awaiting first GPS fix',
                    style: const TextStyle(fontSize: 11, color: FleetTheme.textMuted),
                  ),
                  Text(
                    'Updated ${formatRelativeTime(vehicle.lastLocation?.timestamp ?? vehicle.lastUpdatedAt)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: vehicle.isGpsStale
                          ? FleetTheme.redOffline
                          : FleetTheme.greenMoving,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metric(IconData icon, String value, String label,
      {bool highlight = false}) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: highlight ? FleetTheme.greenMoving : FleetTheme.navyLight,
            ),
            const SizedBox(width: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: highlight ? FleetTheme.greenMoving : FleetTheme.textDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: FleetTheme.textMuted),
        ),
      ],
    );
  }
}
