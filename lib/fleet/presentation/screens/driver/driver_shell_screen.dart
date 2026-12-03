import 'package:flutter/material.dart';
import '../../../app/fleet_theme.dart';
import '../../../domain/models/fleet_user.dart';
import 'active_trip_screen.dart';
import 'assigned_vehicle_screen.dart';
import 'driver_profile_screen.dart';
import 'driver_trip_history_screen.dart';

class DriverShellScreen extends StatefulWidget {
  final FleetUser fleetUser;

  const DriverShellScreen({super.key, required this.fleetUser});

  @override
  State<DriverShellScreen> createState() => _DriverShellScreenState();
}

class _DriverShellScreenState extends State<DriverShellScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      AssignedVehicleScreen(
        fleetUser: widget.fleetUser,
        onOpenActiveTrip: () => setState(() => _tabIndex = 1),
      ),
      ActiveTripScreen(fleetUser: widget.fleetUser),
      DriverTripHistoryScreen(fleetUser: widget.fleetUser),
      DriverProfileScreen(fleetUser: widget.fleetUser),
    ];

    return Scaffold(
      body: IndexedStack(index: _tabIndex, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        onTap: (i) => setState(() => _tabIndex = i),
        selectedItemColor: FleetTheme.greenMoving,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.local_shipping_rounded),
            label: 'My Lorry',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.gps_fixed_rounded),
            label: 'Active Trip',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_rounded),
            label: 'Trips',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
