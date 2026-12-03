import 'package:flutter/material.dart';
import '../../app/fleet_theme.dart';
import '../../domain/models/vehicle_model.dart';

class StatusBadge extends StatelessWidget {
  final VehicleStatus status;
  final bool compact;

  const StatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  static Color colorFor(VehicleStatus status) {
    switch (status) {
      case VehicleStatus.moving:
        return FleetTheme.greenMoving;
      case VehicleStatus.idle:
        return FleetTheme.amberIdle;
      case VehicleStatus.parked:
        return FleetTheme.blueParked;
      case VehicleStatus.offline:
        return FleetTheme.redOffline;
    }
  }

  static String labelFor(VehicleStatus status) {
    switch (status) {
      case VehicleStatus.moving:
        return 'Moving';
      case VehicleStatus.idle:
        return 'Idle';
      case VehicleStatus.parked:
        return 'Parked';
      case VehicleStatus.offline:
        return 'Offline';
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = colorFor(status);
    final label = labelFor(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

String formatDurationShort(Duration d) {
  if (d.inSeconds < 60) return '${d.inSeconds}s';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return '${m}m';
  return '${h}h ${m}m';
}

String formatRelativeTime(DateTime? dt) {
  if (dt == null) return 'Never';
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 45) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}
