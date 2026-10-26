# GrindSheet for iOS

The native SwiftUI version of [GrindSheet](https://github.com/vp-27/GrindSheet), a fitness tracker built around quickly logging workouts and making progress easier to see.

I originally built GrindSheet for the web, then built this iPhone app to explore a more native logging experience and Apple Health integration.

## What's implemented

- **Workout logging:** Log exercises and weights, edit or remove entries, and browse a workout history.
- **Progress tracking:** Charts, exercise details, personal records, and unit preferences (lb/kg). Weights are stored in pounds and converted for display.
- **Workout text import:** Parse pasted workout notes, match names against known exercises, review the matches, and save selected entries.
- **Optional Apple Health integration:** Request HealthKit access and display activity, workouts, sleep, heart-rate, and training-load information where permissions and data are available.
- **Accounts and syncing:** Supabase authentication with exercise records backed by Supabase.

The app also contains a tournament-scoring engine and model types, but **the Compete tab currently says "Coming Soon."** That feature should not be described as shipped.

## Stack

Swift · SwiftUI · HealthKit · Supabase Swift SDK · Xcode

## Run locally

1. Open `GrindSheet_Swift.xcodeproj` in Xcode on a Mac.
2. Resolve the Supabase Swift package dependencies (the repository includes `Package.resolved`).
3. Select a compatible iOS simulator or an iPhone with an iOS 26+ target.
4. Build and run the `GrindSheet_Swift` scheme.

The app is currently configured for an existing Supabase project in `GrindSheet_Swift/Utils/Config.swift`. For a separate deployment, use your own Supabase project and compatible `categories`, `exercises`, and `exercise_logs` tables. This repository does not contain a complete database setup or production migration guide.

HealthKit availability and permissions depend on the device and user settings. Testing HealthKit behavior on a physical device may be necessary.

## Key files

- [`GrindSheet_Swift/Views/`](GrindSheet_Swift/Views) — native screens and UI
- [`GrindSheet_Swift/ViewModels/`](GrindSheet_Swift/ViewModels) — presentation state and workflows
- [`GrindSheet_Swift/Services/DataService.swift`](GrindSheet_Swift/Services/DataService.swift) — exercise storage
- [`GrindSheet_Swift/Services/HealthKitService.swift`](GrindSheet_Swift/Services/HealthKitService.swift) — Apple Health integration
- [`GrindSheet_Swift/Utils/Import/`](GrindSheet_Swift/Utils/Import) — workout text parsing and exercise matching

## Security and development status

The Supabase **anon** key is a client-side key, not a service-role secret. Protecting users' logs depends on correctly configured Supabase **Row Level Security** policies. Database policies have not been verified by this repository-only review.

This is a personal project under active development. Automated coverage is preliminary: the unit test target includes basic weight-conversion and workout-parser checks, while the UI tests remain largely template tests. The native application has not been built or exercised as part of this GitHub documentation pass.
