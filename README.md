# RentLedger

A modern Flutter application for residential and commercial landlords in India to manage properties, track rental income & expenses, handle sub-meter electricity calculations, manage tenant lifecycles, and generate automated settlement statements.

---

## Purpose

Property and tenant management with Firestore backend, Cloudinary storage, and FCM notifications.

## Tech Stack

- **Flutter** with **Riverpod** for state management
- **Cloud Firestore** for offline-first data persistence
- **Cloudinary** for document/image storage
- **Firebase Cloud Functions** for scheduled rollups & FCM
- **go_router** for navigation

## Folder Structure

```
lib/
├── core/           # Constants, utils, theme, widgets
├── data/           # Repositories, Cloudinary service
├── domain/         # Models, calculators, interfaces
├── presentation/   # Screens, app shell
└── providers/      # Riverpod providers
```

## Key Modules

- **LedgerCalculator**: Dashboard metrics, tenant dues, monthly rollups
- **SettlementCalculator**: Exit settlement with pro-rata, EB, deductions
- **PropertyRepository**: Firestore CRUD with offline support
- **TransactionRepository**: Ledger transactions with billing periods

## How to Run

```bash
flutter run                           # Standard run
flutter test                        # Run all tests
flutter build apk --release         # Build APK
```

## Running Tests

```bash
flutter test
```

For the Firestore multi-device sync integration test, start the Auth and
Firestore emulators and run:

```bash
firebase emulators:exec --only auth,firestore \
  'npm --prefix firestore-rules-tests test -- --runInBand multi-device-sync.test.ts'
```

The test uses two independent Firebase app clients and the Auth emulator to
verify authenticated writes in both directions through the other device's
snapshot stream. It is intentionally run separately from `flutter test`
because Firebase host channels are unavailable in Flutter's unit-test runner.

## Conventions

- Read-side migration via `JsonUtils` helpers (never direct casts)
- Optional fields have constructor defaults
- Enums resolve via `enumFromName()` with fallback
- Money rounded to 2 decimals

## Known Issues

- Collection moves/subcollection splits require repo-layer migration
- Derived field backfills (e.g., historic pendingDues) handled at read time

---

## TASKS:

- [developer] Add integration tests for tenant exit wizard PDF generation
- [security] Verify Firestore security rules and composite indexes deployed
- [devops] Add Cloud Function for monthly ledger rollup (source of truth)
- [performance] Add multi-device sync testing setup
- [x] Document data migration handling for schema changes
- [test] Add tests for ledger_rollup.ts Cloud Functions
