# Rent Ledger - Project Summary

## Overview
A Flutter app for landlords to manage rental properties, collect rent, track electricity bills, and handle tenant exit settlements. Built with clean architecture, Riverpod, and Firestore.

## Tech Stack
- **Framework**: Flutter (Dart)
- **State Management**: Riverpod (AsyncNotifier, StreamProvider)
- **Backend**: Firebase Firestore (offline-first)
- **Auth**: Firebase Auth (Google Sign-In)
- **Storage**: Cloudinary (images/receipts)
- **PDF**: pdf package for reports
- **Routing**: GoRouter
- **Testing**: flutter_test, mocktail

## Features Implemented

### Property Management
- Create/edit/archive properties
- Set base rent, maintenance, electricity config
- Property status: VACANT, OCCUPIED, UNDER_MAINTENANCE
- Electricity types: SUB_METER, FIXED, DIRECT_EB

### Tenant Management
- Onboard tenants with advance deposit
- Lease dates, rent/maintenance overrides
- Documents & ID proof storage
- Status: ACTIVE, NOTICE_GIVEN, EXITED

### Rent Collection (Transaction Entry)
- Rent payment
- Maintenance fee
- EB bill (per-unit or total bill mode)
- Water bill
- Advance deposit
- Property expense (categorized)
- Waiver (with mandatory reason)
- Billing period picker (decoupled from entry date)
- Receipt & meter photo uploads

### Dashboard
- Portfolio overview (properties, tenants, income)
- Monthly income/expense trend (6 months)
- Pending dues per tenant (carried forward)
- Quick actions: call, WhatsApp remind

### Tenant Exit Wizard (4 Steps)
1. **Exit Details**: Date, pro-rata option, notice period
2. **Electricity**: Final meter reading (SUB_METER)
3. **Deductions**: Presets + custom, handover checklist
4. **Confirmation**: Settlement preview, refund/collection, PDF statement

### Settlement Calculator
- Full audit trail (expected vs paid per category)
- Pro-rata exit month rent
- Notice period shortfall
- SUB_METER exit reading
- Custom deductions
- Deposit refund tracking
- Post-exit payment recording

### Reports
- Filterable transaction list
- Date range, property, tenant, type, category
- CSV export
- PDF export (monthly, settlement)

## Test Coverage
- **Unit Tests** (20): LedgerCalculator, SettlementCalculator, Tenant model, AppException, CommunicationUtils, EbDetails
- **Widget Tests** (19): Navigation, Dashboard, PropertyDetail, TransactionEntry
- **Total**: 39 tests passing

## Key Files

### Domain Services
- `lib/domain/services/ledger_calculator.dart` - Dashboard, dues, rollups
- `lib/domain/services/settlement_calculator.dart` - Exit settlements

### Repository Implementations
- `lib/data/repositories/tenant_repository_impl.dart`
- `lib/data/repositories/transaction_repository_impl.dart`
- `lib/data/repositories/property_repository_impl.dart`
- `lib/data/repositories/ledger_repository_impl.dart`

### Providers
- `lib/providers/tenant_providers.dart`
- `lib/providers/transaction_providers.dart`
- `lib/providers/property_providers.dart`
- `lib/providers/auth_providers.dart`

### Key Screens
- `lib/presentation/screens/dashboard/dashboard_screen.dart`
- `lib/presentation/screens/transactions/transaction_entry_sheet.dart`
- `lib/presentation/screens/tenants/tenant_exit_wizard_screen.dart`
- `lib/presentation/screens/properties/property_detail_screen.dart`
- `lib/presentation/screens/reports/reports_screen.dart`

## Firestore Structure
```
users/{uid}/
  properties/{propertyId}/
    tenants/{tenantId}/
    transactions/{transactionId}/
    monthly_ledgers/{period}/
  tenants/ (collection group)
  transactions/ (collection group)
```

## Security Rules
- `firestore.rules` - Owner-based access control
- All collections scoped to `ownerId` / `uid`

## Run Commands
```bash
flutter test                 # Run all tests
flutter test test/...        # Run specific test file
flutter run                  # Run app
flutter analyze              # Static analysis
```

## Documentation
- `docs/ARCHITECTURE.md` - System architecture
- `docs/BREADCRUMBS_DESIGN.md` - Navigation & breadcrumb design
- `docs/DATA_MODELS.md` - All domain models reference
- `docs/CALCULATORS.md` - Calculator algorithms & edge cases
- `docs/PENDING_TASKS.md` - Task tracker & known issues
- `docs/PROJECT_SUMMARY.md` - This file
