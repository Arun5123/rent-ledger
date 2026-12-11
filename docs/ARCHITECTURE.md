# Rent Ledger - Architecture Overview

## Navigation

The application uses `go_router` with `StatefulShellRoute.indexedStack` for main navigation tabs.
For nested routes, breadcrumbs provide context. See `docs/BREADCRUMBS_DESIGN.md` for the breadcrumb implementation strategy and integration guide.

## Project Structure

```
lib/
├── app.dart                          # App entry point with routing
├── main.dart                         # Main bootstrap
├── core/                             # Shared utilities & foundations
│   ├── constants/                    # App-wide constants
│   ├── errors/                       # Exception handling
│   ├── router/                       # GoRouter configuration
│   ├── theme/                        # Material theme
│   ├── utils/                        # Formatters, validators, JSON utils
│   └── widgets/                      # Reusable UI components
├── data/                             # Data layer (repositories, services)
│   ├── repositories/                 # Firestore implementations
│   └── services/                     # PDF, export, notifications
├── domain/                           # Business logic (pure Dart)
│   ├── models/                       # Immutable domain models
│   ├── repositories/                 # Repository interfaces
│   └── services/                     # Calculators (ledger, settlement)
├── presentation/                     # UI layer
│   ├── screens/                      # Feature screens
│   └── app_shell.dart                # Main navigation shell
└── providers/                        # Riverpod state management
```

## Key Domain Models

- **Property**: Rental unit with base rent, maintenance, electricity config
- **Tenant**: Occupant with lease dates, overrides, exit settlement details
- **LedgerTransaction**: Income/expense entry with billing period
- **MonthlyLedger**: Aggregated month snapshot
- **TenantExitDetails**: Immutable exit settlement snapshot

## Core Calculators

1. **LedgerCalculator** - Dashboard metrics, tenant dues, monthly rollups
2. **SettlementCalculator** - Tenant exit settlement with pro-rata, EB, deductions

## Data Flow

```
Firestore → Repository → Provider → Calculator → UI
```

## Electricity Billing Types

- **SUB_METER**: Sub-meter reading × rate per unit
- **FIXED**: Fixed monthly amount
- **DIRECT_EB**: Tenant pays electricity directly

## Tenant Lifecycle

1. Onboard → advance recorded → property OCCUPIED
2. Monthly collections (rent, maintenance, EB)
3. Exit wizard → settlement calculated → property VACANT
4. Post-exit payments recorded if needed

## Testing

- Unit tests: `test/*_test.dart` for calculators & models
- Widget tests: Navigation, screen rendering
- Run: `flutter test`
