# Machan Lorry Fleet Tracking, Maintenance & Expense App — Firebase Architecture

## 1. System Overview
A mobile-only (Android & iOS) fleet tracking, maintenance, and expense management application built with:
- **Flutter (Dart)** — Clean Architecture / Feature-based structure
- **Riverpod (`flutter_riverpod`)** — State management
- **100% Firebase Backend**:
  - **Firebase Authentication** (Owner Email/Password + Driver Mobile/PIN & Mobile/OTP — no browser login)
  - **Cloud Firestore** (Real-time streams for live fleet map, trips, GPS history, alerts, maintenance, expenses, and login audit logs)
  - **Firebase Cloud Messaging (FCM) + Local Notifications** (Push & foreground alerts)
- **Google Maps Flutter SDK** — Live multi-lorry markers & trip route playback
- **Background GPS + SQLite Offline Queue** — `flutter_background_service` + `geolocator` + `sqflite`

Initial fleet consists of **3 lorries** (extensible to add more at any time).

---

## 2. Folder Structure

```text
d:\flutter\fin_tracker\
├── firestore.rules                       # Role-based Firestore security rules
├── firestore.indexes.json                # Composite indexes for trips, locations, alerts, expenses
├── lib/
│   ├── main_fleet.dart                   # Direct entry point: flutter run -t lib/main_fleet.dart
│   ├── apps_screen.dart                  # App switcher (Machan Lorry Fleet & Personal Finance Tracker)
│   └── fleet/
│       ├── app/
│       │   ├── fleet_app.dart            # ProviderScope + Dark Navy / White / Green theme
│       │   └── fleet_theme.dart          # Dark navy (#0A1628), crisp white, green (#10B981)
│       ├── core/
│       │   ├── config/fleet_config.dart  # Fleet thresholds, seeded credentials reference
│       │   ├── services/
│       │   │   ├── background_gps_service.dart  # Adaptive 12s moving / 45s idle + offline queue
│       │   │   ├── fcm_service.dart             # FCM token registration & local alert display
│       │   │   └── telemetry_calculator.dart    # Haversine distance, status & stop detection
│       │   └── storage/
│       │       ├── local_gps_queue.dart         # SQLite offline GPS queue (idempotent batch sync)
│       │       └── session_preferences.dart     # Remembered login details & server/app prefs
│       ├── domain/
│       │   └── models/
│       │       ├── fleet_user.dart              # User role, auth metadata, login history summary
│       │       ├── driver_model.dart            # Driver profile, license, PIN, assignedVehicleId
│       │       ├── vehicle_model.dart           # Lorry details, status, live location, insurance
│       │       ├── trip_model.dart              # Active/completed trip, distance, stops
│       │       ├── location_point.dart          # GPS sample (lat, lng, speed, accuracy, mocked)
│       │       ├── fleet_alert.dart             # Overspeed, GPS offline, maintenance, trip alerts
│       │       ├── maintenance_record.dart      # Service, tyres, oil, insurance, repair cost
│       │       ├── fleet_expense.dart           # Fuel, toll, driver bata, loading, tax expenses
│       │       └── login_audit_log.dart         # Full login/access log entry
│       ├── data/
│       │   └── repositories/
│       │       ├── auth_repository.dart         # Owner/Driver Firebase Auth + Login Audit + Seeding
│       │       ├── fleet_repository.dart        # Vehicles, drivers, 1-driver-per-vehicle assignment
│       │       ├── trip_repository.dart         # Start/End trip (1 active trip/vehicle), route playback
│       │       ├── maintenance_repository.dart  # Maintenance records & upcoming reminders
│       │       ├── expense_repository.dart      # Vehicle & trip expense tracking + summaries
│       │       └── alert_repository.dart        # Live alerts stream & acknowledge/read
│       └── presentation/
│           ├── providers/
│           │   └── fleet_providers.dart         # Riverpod providers & StreamProviders
│           ├── widgets/
│           │   ├── status_badge.dart            # Moving / Idle / Parked / Offline indicators
│           │   ├── vehicle_card.dart            # Lorry summary card with speed, driver, last seen
│           │   └── login_details_sheet.dart     # Shows ALL Machan & Driver login details
│           └── screens/
│               ├── splash_screen.dart
│               ├── auth/
│               │   ├── login_screen.dart        # Owner & Driver login + All Login Details panel
│               │   └── driver_otp_screen.dart   # Firebase Phone OTP verification
│               ├── owner/
│               │   ├── owner_shell_screen.dart  # Bottom navigation for Owner
│               │   ├── owner_dashboard_screen.dart
│               │   ├── live_map_screen.dart     # All 3 lorries on Google Maps
│               │   ├── vehicle_list_screen.dart
│               │   ├── vehicle_details_screen.dart
│               │   ├── driver_management_screen.dart
│               │   ├── trip_history_screen.dart
│               │   ├── trip_playback_screen.dart
│               │   ├── alerts_screen.dart
│               │   ├── reports_screen.dart      # Daily/Weekly/Monthly distance & expense charts
│               │   ├── maintenance_screen.dart
│               │   ├── expenses_screen.dart     # Basic fleet expense tracking
│               │   └── owner_settings_screen.dart # Login Audit Logs & Thresholds
│               └── driver/
│                   ├── driver_shell_screen.dart
│                   ├── assigned_vehicle_screen.dart
│                   ├── active_trip_screen.dart  # Start/End trip, live speed/distance/queue, quick expense
│                   ├── driver_trip_history_screen.dart
│                   └── driver_profile_screen.dart
└── docs/
    ├── FIREBASE_SETUP.md
    └── DEPLOYMENT_GUIDE.md
```

---

## 3. Firestore Collections

| Collection | Purpose |
|---|---|
| `fleet_users` | Auth profile (`owner` or `driver`), `assignedVehicleId`, `fcmToken`, `lastLoginAt`, `lastLoginDevice`, `loginCount` |
| `fleet_drivers` | Driver profile, mobile, PIN, license details, `assignedVehicleId`, `status` (`active`/`inactive`) |
| `fleet_vehicles` | Lorry metadata (regNo, model, capacity, insurance, expiry dates), `currentDriverId`, `activeTripId`, `status`, `lastLocation`, `overspeedLimitKmh` |
| `fleet_trips` | Active & completed trips, distance, max/avg speed, `stops[]`, `idleDurationSec`, `parkedDurationSec` |
| `fleet_location_history` | Time-ordered GPS points (`tripId_timestampMs` doc IDs for idempotent offline batch sync) |
| `fleet_alerts` | Overspeed, GPS offline, maintenance due, insurance expiry, trip start/end alerts |
| `fleet_maintenance` | Oil change, tyres, brakes, engine, insurance, permit, fitness records & costs |
| `fleet_expenses` | Fuel (liters + odometer), toll, driver bata, repairs, loading & miscellaneous lorry expenses |
| `fleet_login_logs` | Every login attempt (success/failure, role, email/mobile, auth method, device, timestamp) |

---

## 4. Core Business Rules

1. **Initial 3 Lorries, Extensible**: Auto-seeds 3 lorries (`TN-09-AB-1001`, `TN-09-CD-2002`, `TN-09-EF-3003`) and 3 drivers on first Owner initialization; Owner can add more lorries anytime.
2. **One Active Driver Per Vehicle**: Assigning a driver uses a Firestore transaction to clear any previous driver on that vehicle and update both driver and vehicle records atomically.
3. **One Active Trip Per Vehicle**: `startTrip` checks in a Firestore transaction that the vehicle has no active trip and that the requesting driver is currently assigned to that vehicle.
4. **Strict Driver Isolation**: Firestore Security Rules and app queries enforce that drivers can only read/update their own assigned `vehicleId` and own `trips`.
5. **GPS Accuracy & Adaptive Intervals**:
   - Moving (`>= 5 km/h`): upload every **12 seconds**.
   - Idle (`< 5 km/h`): adaptive upload every **45 seconds**.
   - Distance is accumulated only when `accuracy <= 40m`, step >= 15m, implied speed <= 150 km/h, and `!isMocked`.
   - Offline points are saved to SQLite `gps_queue` and batch-uploaded (`WriteBatch`) when connectivity returns.
6. **Status Differentiation**:
   - `moving`: fresh update (<= 2 min) & speed >= 5 km/h
   - `idle`: fresh update (<= 2 min) & speed < 5 km/h for < 5 min
   - `parked`: fresh update (<= 2 min) & speed < 5 km/h for >= 5 min
   - `offline`: no GPS update for > 2 min
