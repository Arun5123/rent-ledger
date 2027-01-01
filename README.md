# RentLedger

A modern Flutter application for residential and commercial landlords in India to manage properties, track rental income & expenses, handle sub-meter electricity calculations, manage tenant lifecycles, and generate automated settlement statements.

---

## Purpose

Property and tenant management with Firestore backend, Cloudinary storage, and FCM/local notifications.

## Tech Stack

- **Flutter 3.x / Dart 3.x** with **Riverpod** for state management
- **Cloud Firestore** for offline-first data persistence
- **Cloudinary** for document/image storage
- **Firebase Cloud Functions** (TypeScript) for scheduled rollups & FCM
- **go_router** for navigation
- **shared_preferences** + **path_provider** for bounded offline mutation queue with durable disk fallback
- **flutter_local_notifications** for local rent-due reminders

## Folder Structure

```
lib/
├── core/           # Constants, utils, theme, widgets
├── data/           # Repositories, services (report_exporters, offline queue, notifications)
├── domain/         # Models (LedgerTransaction, Tenant, Property, ReportBundle), calculators, interfaces
├── presentation/   # Screens (dashboard, properties, tenants, transactions, reports, settings)
└── providers/      # Riverpod providers (transaction, tenant, property, auth, notifications)
```

## Key Modules

- **LedgerCalculator**: Dashboard metrics, tenant dues, monthly rollups (client & server)
- **SettlementCalculator**: Exit settlement with pro-rata, EB, deductions
- **PropertyRepository / TenantRepository / TransactionRepository**: Firestore CRUD with offline support
- **OfflineMutationQueue**: bounded, durable offline-write queue with retry & pruning
- **NotificationService**: local rent-due reminders (beginning-of-month + configurable days) and tenant-specific overdue reminders
- **ReportExporters**: PDF / Excel / CSV generation from filtered ledger data

## How to Run

```bash
flutter run                           # Standard run
flutter test                          # Run all tests
flutter build apk --release           # Build APK
```

### FCM (push notification) configuration

FCM Cloud Functions are called by build-time URLs so the production function endpoint is never hard-coded in the client. Provide them via `--dart-define`:

```bash
flutter run   --dart-define=FCM_REMOVE_TOKENS_URL=https://.../removeAllFcmTokens   --dart-define=FCM_SEND_REMINDER_URL=https://.../sendFcmRentReminder
```

If these are not set, FCM calls are skipped with a debug log (no crash).

### Local notification permissions

On first run, the app requests local notification permissions. Reminders are scheduled via `flutter_local_notifications` and work entirely offline.

## Running Tests

```bash
flutter test
```

### Multi-device sync integration test

The multi-device sync tests are in `test/sync_test.dart` and run with the standard test suite:

```bash
flutter test test/sync_test.dart
```

The test uses in-memory LedgerCalculator rollups to verify:
- Transaction deduplication across devices
- Property-wise aggregation
- Billing period filtering
- Order independence
- Offline merge / network partition handling
- Payment method preservation on edits

## Offline Mutation Queue

The app queues Firestore writes locally when the device is offline and flushes them when connectivity returns or the app resumes.

### How it works

- Every Firestore write (create, update, delete) from a repository is wrapped as a `QueuedFirestoreMutation` and persisted to `SharedPreferences` via `OfflineMutationQueue.enqueueBatch()`.
- A durable disk fallback (via `path_provider`) mirrors pruned mutations so pending work survives `SharedPreferences` data loss.
- `OfflineMutationQueueLifecycle` triggers a flush whenever the app resumes; `offlineMutationQueueProvider` flushes whenever connectivity is restored.
- The `OfflineMutationStatusBanner` shows failed/conflicted mutations with per-mutation retry and a "Retry all" action.

### Bounding & pruning

- **`maxStoredMutations` (100)**: pending mutations cap. Enqueuing beyond this throws `OfflineMutationQueueFullException` so callers handle backpressure rather than silently dropping work.
- **`maxTerminalMutations` (25)**: terminal (synced/failed/conflict) mutations retained in prefs; oldest pruned first to stay within the bound.
- **`maxPersistentMutations` (50)**: durable disk fallback; newest mutations retained, used to recover pending mutations when SharedPreferences data is missing or corrupt.

## Reports & Filtering

The Reports screen (`ReportsScreen`) supports:

- **Date range**: presets (this month, last month, financial year) + custom picker
- **Property**: dropdown (All + user's properties)
- **Tenant**: dropdown (All + active tenants)
- **Category**: Income / Expense / All (ChoiceChips)
- **Payment method**: Cash, UPI, Bank transfer, Cheque, Other + All (ChoiceChips)
- **Transaction types**: multi-select FilterChips for all `TransactionType` values
- **Search**: free-text across tenant name, notes, type, transaction ID

Exports:
- **PDF** — auditor-ready statement with period summary, property-wise net, and full transaction table
- **Excel** — workbook with Summary, By Property, and Transactions sheets
- **CSV** — plain CSV for spreadsheet import

## Monthly Ledger Rollup

- **Client-side** (`LedgerCalculator.rollUp`) for instant dashboard/offline use.
- **Server-side** (`ledger_rollup.ts` Cloud Function) is the source of truth for `MonthlyLedger` documents; includes idempotency checks, deduplication, and rollback logging.

## Conventions

- Read-side migration via `JsonUtils` helpers (never direct casts)
- Optional fields have constructor defaults
- Enums resolve via `enumFromName()` with fallback
- Money rounded to 2 decimals

## Known Issues

- Collection moves/subcollection splits require repo-layer migration
- Derived field backfills (e.g., historic pendingDues) handled at read time
- Offline mutation queue caps pending writes at `maxStoredMutations` (100); enqueueing beyond this throws `OfflineMutationQueueFullException`

---

## TASKS:

- [developer] Add integration tests for tenant exit wizard PDF generation
- [security] Verify Firestore security rules and composite indexes deployed
- [devops] Add Cloud Function for monthly ledger rollup (source of truth) — **DONE** (ledger_rollup.ts)
- [performance] Add multi-device sync testing setup — **DONE** (sync_test.dart + flutter test)
- [x] Document data migration handling for schema changes
- [x] Document offline mutation queue features in README
- [test] Add tests for ledger_rollup.ts Cloud Functions
