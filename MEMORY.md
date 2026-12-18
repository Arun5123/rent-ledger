MEMORY:

# RentLedger Project Overview

## Purpose
A modern Flutter application for residential and commercial landlords in India to manage properties, track rental income & expenses, handle sub-meter electricity calculations, manage tenant lifecycles, and generate automated settlement statements.

## Tech Stack
- **Flutter** with **Riverpod** for state management
- **Cloud Firestore** for offline-first data persistence with snapshot listeners
- **Cloudinary** for document/image storage
- **Firebase Cloud Functions** for scheduled rollups & FCM notifications
- **go_router** for navigation
- **shared_preferences** + **path_provider** for bounded offline mutation queue with durable disk fallback

## Folder Structure
```
lib/
├── core/           # Constants (FsPaths), errors (AppException), utils
├── data/           # Repositories, Cloudinary service, offline mutation queue
│   ├── repositories/  # FirestoreTenantRepository, etc. + OfflineMutationQueue
│   └── services/      # OfflineAttachmentStore, notification services
├── domain/         # Models (Tenant, LedgerTransaction, etc.), calculators, validators
│   ├── models/        # Enums, core domain models
│   └── services/      # ExitSettlementValidator, LedgerCalculator, SettlementCalculator
├── presentation/   # Screens, app shell, Riverpod providers
└── providers/      # Riverpod state management
```

## Key Modules
- **LedgerCalculator**: Dashboard metrics, tenant dues, monthly rollups
- **SettlementCalculator**: Exit settlement with pro-rata, EB, deductions
- **ExitSettlementValidator**: Validates post-exit payments and refund logic
- **FirestoreTenantRepository**: Main repo with CRUD, offline mutation queue integration
- **OfflineMutationQueue**: Bounded durable queue (maxStored=100, maxTerminal=25, maxPersistent=50)
- **OfflineAttachmentStore**: Manages Cloudinary uploads with retry logic
- **TransactionRepository**: Ledger transactions with billing periods

## How to Run Tests
```bash
flutter test  # Runs all unit tests (237 passed)
flutter test integration_test/  # Integration tests with emulators
```

## Conventions
- **Read-side migration via `JsonUtils` helpers** (never direct casts)
- **Optional fields have constructor defaults**
- **Enums resolve via `enumFromName()` with fallback**
- **Money rounded to 2 decimals**
- **All repository methods wrapped in `guardAsync()`** to convert platform exceptions to `AppException`
- **Transaction operations use Firestore transactions** for data consistency
- **Offline mutation queue caps pending writes at `maxStoredMutations` (100)**; enqueueing beyond this throws `OfflineMutationQueueFullException`
- **Terminal mutations pruned to `maxTerminalMutations` (25)** oldest first
- **Persistent disk fallback capped at `maxPersistentMutations` (50)** newest retained

## Known Issues
- Collection moves/subcollection splits require repo-layer migration
- Derived field backfills (e.g., historic pendingDues) handled at read time
- Offline mutation queue caps pending writes at `maxStoredMutations` (100); enqueueing beyond this throws `OfflineMutationQueueFullException`
- FCM calls require `--dart-define` flags; skipped with debug log if not set
