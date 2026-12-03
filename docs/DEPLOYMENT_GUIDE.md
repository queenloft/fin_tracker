# Installation & Mobile Deployment Guide

## 1. Prerequisites
- Flutter SDK `>= 3.10.0` (verified with Flutter 3.38.2)
- Android Studio / Xcode
- Google Maps API key configured in:
  - `android/app/src/main/AndroidManifest.xml` (`com.google.android.geo.API_KEY`)
  - `ios/Runner/AppDelegate.swift` (`GMSServices.provideAPIKey(...)`)
- Firebase project `goldscheme-b4f0e` (`google-services.json` / `GoogleService-Info.plist`)

## 2. Permissions Configured
### Android (`android/app/src/main/AndroidManifest.xml`)
- `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`
- `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `WAKE_LOCK`
- `POST_NOTIFICATIONS`
- Foreground service declaration: `id.flutter.flutter_background_service.BackgroundService` (`foregroundServiceType="location"`)

### iOS (`ios/Runner/Info.plist`)
- `NSLocationWhenInUseUsageDescription`
- `NSLocationAlwaysAndWhenInUseUsageDescription`
- `NSLocationAlwaysUsageDescription`
- `UIBackgroundModes`: `location`, `fetch`, `remote-notification`
- `BGTaskSchedulerPermittedIdentifiers`: `dev.flutter.background.refresh`

## 3. Running & Building the Mobile App
### Default Entry Point (Machan Lorry Fleet)
```bash
flutter pub get
flutter run
```

### Build Release APK / App Bundle (Android)
```bash
flutter build apk --release
flutter build appbundle --release
```

### Build iOS Archive
```bash
flutter build ipa --release
```

### Accessing Personal Finance Tracker
From the Owner app, open **Manage -> Settings & Login Audit -> Open Personal Finance Tracker**.

## 4. Running Tests
```bash
flutter test
```
