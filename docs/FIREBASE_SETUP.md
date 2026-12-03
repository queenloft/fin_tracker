# Firebase Setup Guide — Machan Lorry Fleet

Project configured in repo: `goldscheme-b4f0e` (via `firebase.json` & `lib/firebase_options.dart`).

## 1. Enable Firebase Authentication Providers
In **Firebase Console -> Authentication -> Sign-in method**:
1. Enable **Email/Password** (used for Owner login and Driver Mobile+PIN login).
2. Enable **Phone** (used for Driver Mobile+OTP login).
   - For Android Phone Auth, add your debug & release SHA-1 / SHA-256 fingerprints in Project Settings -> Your Android App.

## 2. Enable Cloud Firestore & Deploy Rules/Indexes
1. Ensure **Cloud Firestore** is created in Production or Test mode.
2. Deploy security rules and composite indexes from the repository root:
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes
   ```

## 3. Enable Firebase Cloud Messaging (FCM)
1. In **Firebase Console -> Project Settings -> Cloud Messaging**, verify FCM API (V1) is enabled.
2. For Android, `android/app/google-services.json` is already mapped to `goldscheme-b4f0e`.
3. For iOS, upload your APNs Auth Key (`.p8`) under Project Settings -> Cloud Messaging -> Apple app configuration.

## 4. Initial Seed & All Login Details
On the first Owner login with:
- **Owner Email**: `machan.owner@fleet.app`
- **Owner Password**: `Machan@2026`

The app automatically provisions the Owner account and seeds **3 lorries** and **3 drivers** in Firestore (`fleet_vehicles` and `fleet_drivers`):
1. `TN-09-AB-1001` (Tata Prima 5530.S) — Driver: `Murugan S` (`+919876543201`, PIN: `111122`)
2. `TN-09-CD-2002` (Ashok Leyland 4220) — Driver: `Karthik R` (`+919876543202`, PIN: `222233`)
3. `TN-09-EF-3003` (BharatBenz 3528C) — Driver: `Senthil K` (`+919876543203`, PIN: `333344`)

All login credentials and the last session summary are visible directly on the mobile **Login Screen** under **"Machan All Login Details"**, and every login attempt is audited in `Settings -> All Login Details & Access Audit`.
