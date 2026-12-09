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
- **shared_preferences** + **path_provider** for bounded offline mutation queue with durable disk fallback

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
- **OfflineMutationQueue**: bounded, durable offline-write queue with retry & pruning

## How to Run

```bash
flutter run                           # Standard run
flutter test                        # Run all tests
flutter build apk --release         # Build APK
```

### FCM (push notification) configuration

FCM Cloud Functions are called by build-time URLs so the production function
endpoint is never hard-coded in the client. Provide them via `--dart-define`:

```bash
flutter run   --dart-define=FCM_REMOVE_TOKENS_URL=https://.../removeAllFcmTokens   --dart-define=FCM_SEND_REMINDER_URL=https://.../sendFcmRentReminder
```

If these are not set, FCM calls are skipped with a debug log (no crash).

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

## Offline Mutation Queue

The app queues Firestore writes locally when the device is offline and flushes
them when connectivity returns or the app resumes. This keeps the ledger
available and writable regardless of network state.

### How it works

- Every Firestore write (create, update, delete) from a repository is wrapped
  as a `QueuedFirestoreMutation` and persisted to `SharedPreferences` via
  `OfflineMutationQueue.enqueueBatch()`.
- A durable disk fallback (via `path_provider`) mirrors pruned mutations so
  pending work survives `SharedPreferences` data loss.
- `OfflineMutationQueueLifecycle` triggers a flush whenever the app resumes;
  `offlineMutationQueueProvider` flushes whenever connectivity is restored.
- The `OfflineMutationStatusBanner` shows failed/conflicted mutations with
  per-mutation retry and a "Retry all" action.

### Bounding & pruning

- **`maxStoredMutations` (100)**: pending mutations cap. Enqueuing beyond this
  throws `OfflineMutationQueueFullException` so callers handle backpressure
  rather than silently dropping work.
- **`maxTerminalMutations` (25)**: terminal (synced/failed/conflict)
  mutations retained in prefs; oldest pruned first to stay within the bound.
- **`maxPersistentMutations` (50)**: durable disk fallback; newest mutations
  retained, used to recover pending mutations when SharedPreferences data is
  missing or corrupt.

## Conventions

- Read-side migration via `JsonUtils` helpers (never direct casts)
- Optional fields have constructor defaults
- Enums resolve via `enumFromName()` with fallback
- Money rounded to 2 decimals

## Known Issues

- Collection moves/subcollection splits require repo-layer migration
- Derived field backfills (e.g., historic pendingDues) handled at read time
- Offline mutation queue caps pending writes at `maxStoredMutations` (100);
  enqueueing beyond this throws `OfflineMutationQueueFullException`

---

## TASKS:

- [developer] Add integration tests for tenant exit wizard PDF generation
- [security] Verify Firestore security rules and composite indexes deployed
- [devops] Add Cloud Function for monthly ledger rollup (source of truth)
- [performance] Add multi-device sync testing setup
- [x] Document data migration handling for schema changes
- [x] Document offline mutation queue features in README
- [test] Add tests for ledger_rollup.ts Cloud Functions
