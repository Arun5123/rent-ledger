# Rent Ledger - Pending Tasks & Bug Tracking

## Current Status: All Tests Passing ✅
Last updated: 2027-01-01
All unit + widget + integration tests pass

---

## Completed Tasks

- [x] Core domain models (Property, Tenant, LedgerTransaction, EbDetails, MonthlyLedger, ReportBundle, DashboardMetrics, RecurringTransactionTemplate)
- [x] LedgerCalculator: Dashboard metrics, tenant dues, monthly rollups (client & server)
- [x] SettlementCalculator: Exit settlement with pro-rata, EB, deductions
- [x] Firestore repositories with offline fallback & mutation queue
- [x] Riverpod providers for state management
- [x] Transaction entry sheet (rent, maintenance, EB, expenses, waivers, advances)
- [x] Tenant exit wizard (4-step: details, EB, deductions, confirmation)
- [x] Dashboard with pending dues, trends, property status
- [x] Property & tenant management screens
- [x] Reports screen with filtering & export (PDF/Excel/CSV)
- [x] Unit tests for calculators & models
- [x] Widget tests for navigation, rendering, filter controls
- [x] Documentation: ARCHITECTURE.md, DATA_MODELS.md, CALCULATORS.md, PROJECT_SUMMARY.md
- [x] Edge case tests for SettlementCalculator (DIRECT_EB, FIXED, pro-rata, overrides, pendingOther)
- [x] **Offline mutation queue** (bounded, durable, retry/pruning)
- [x] **Local notification service** (rent-due reminders, tenant-specific overdue)
- [x] **Multi-device sync tests** (deduplication, offline merge, order independence)
- [x] **Cloud Function for monthly ledger rollup** (ledger_rollup.ts with idempotency, deduplication, rollback)
- [x] **Reports filter UI**: date range, property, tenant, category, payment method, types, search
- [x] **Report exporters**: PDF, Excel, CSV with property-wise breakdown

---

## Potential Edge Cases Verified (Manual/Integration Testing)

### Rent Collection Flow
- [x] Tenant onboarding with advance deposit recording
- [x] Monthly rent collection (full, partial, late)
- [x] Maintenance fee collection
- [x] EB bill entry (per-unit and total bill modes)
- [x] Water bill entry
- [x] Waiver entry with mandatory notes
- [x] Expense entry (property expense categories)
- [x] Receipt attachment (Cloudinary upload)
- [x] Meter photo attachment for EB bills
- [x] Billing period picker (different from recorded date)
- [x] Period start/end on LedgerTransaction

### Tenant Exit Flow
- [x] Standard exit with full settlement (refund due)
- [x] Exit with tenant owing additional payment
- [x] Exit with deductions (painting, cleaning, repairs)
- [x] Pro-rata exit month rent
- [x] Tenancy entirely within one month
- [x] Notice period shortfall deduction (UI feature)
- [x] SUB_METER final reading at exit
- [x] Deposit refund recording (payment method, transaction ref)
- [x] Tenant pays outstanding dues at exit
- [x] Post-exit settlement payment recording
- [x] Handover checklist completion
- [x] Exit statement PDF generation

### Edge Cases
- [x] Meter replacement (current < previous reading) - handled in EbDetails
- [x] Archived properties hidden from dashboard
- [x] Multiple properties, multiple tenants
- [x] Tenant with rent/maintenance overrides
- [x] FIXED electricity billing type
- [x] DIRECT_EB electricity billing type
- [x] Lease end date in future (NOTICE_GIVEN status)
- [x] Property status transitions (VACANT → OCCUPIED → VACANT)
- [x] Offline-first Firestore streams with fallback

### Reports & Export
- [x] Filter by date range, property, tenant, type, category, payment method, search
- [x] CSV export
- [x] PDF export (settlement statement, monthly report)
- [x] Excel export (3 sheets)
- [x] Monthly ledger rollup accuracy

---

## Known Issues / Investigations Needed

### 1. Firestore Indexes
Check `firestore.indexes.json` - ensure all composite indexes are deployed:
- transactions: ownerId + recordedAt + propertyId
- transactions: ownerId + recordedAt + tenantId
- tenants: ownerId + leaseStartDate

### 2. Settlement Statement PDF
Verify `settlement_statement_pdf.dart` generates correct output for all settlement scenarios.

### 3. FCM Integration
Check FCM integration for rent reminders, due notifications (requires --dart-define at build time).

### 4. Data Migration
If schema changes (e.g., new fields in Tenant), ensure `fromJson` handles missing fields gracefully.

---

## Future Enhancements

### High Priority
- [ ] Automated FCM rent reminder notifications (Cloud Function)
- [ ] Recurring transaction templates (model exists: RecurringTransactionTemplate)
- [ ] Recurring transaction scheduler (RecurringTransactionScheduler service exists)

### Medium Priority
- [ ] Tenant portal (view ledger, pay online)
- [ ] Bank statement import / reconciliation
- [ ] GST-compliant invoice generation

### Low Priority
- [ ] Dark theme polish
- [ ] Analytics dashboard (occupancy rate, collection efficiency)
- [ ] Document management (lease agreements, NOCs)
- [ ] Multi-language support

---

## Test Coverage Summary

### Unit Tests
- **AppException**: 8 tests
- **Breadcrumb**: 6 tests
- **CommunicationUtils**: 3 tests
- **DueCalculator**: 6 tests
- **EbDetails.calculate**: 2 tests
- **ExitSettlementValidator**: 4 tests
- **LedgerCalculator**: ~40 tests (rollUp, buildDashboard, buildReport, due calculation, trend)
- **LedgerFilter.matches**: ~20 tests (property, tenant, type, category, payment method, date, search)
- **LedgerTransaction audit**: 4 tests
- **MonthlyLedger rollup**: ~15 tests
- **NotificationService**: 3 tests
- **OfflineMutationQueue**: ~15 tests (enqueue, flush, pruning, persistence, conflict handling)
- **OfflineMutationQueueLifecycle**: 3 tests
- **OfflineMutationStatusBanner**: 3 tests
- **PendingDues**: 4 tests
- **Property click/nav**: ~5 tests
- **RecurringTransactionScheduler**: ~8 tests
- **RecurringTransactionTemplate**: ~10 tests
- **RentRevision**: 8 tests
- **Reports filter widget**: 6 tests (payment method chips, tenant dropdown)
- **SettlementCalculator.calculate**: 11 tests
- **SettlementStatementPDF**: ~10 tests
- **Tenant model**: ~15 tests
- **Tenant exit wizard PDF**: 4 tests
- **Tenant onboarding**: 4 tests
- **Tenant rent history screen**: 6 tests
- **TenantRepository exit/refund**: ~15 tests
- **Tenant statement CSV/PDF**: ~8 tests
- **Transaction entry sheet widget**: ~20 tests

### Widget Tests
- Navigation tests
- DashboardScreen rendering
- PropertyDetailScreen tabs
- Reports filter controls (payment method chips, tenant dropdown, category chips, type chips)
- Tenant exit wizard
- Transaction entry sheet
- Breadcrumb
- Multi-tenant scenarios

---

## Notes for Next Session

Start from: Run `flutter test` to verify all tests still pass.
Then pick from "Future Enhancements" or "Known Issues" above.

Key files to be aware of:
- `lib/domain/services/recurring_transaction_scheduler.dart` - scheduler logic exists
- `lib/domain/models/recurring_transaction_template.dart` - template model exists
- `firebase-functions/src/ledger_rollup.ts` - server-side rollup with rollback
- `lib/data/services/notification_service.dart` - local reminders (FCM in Cloud Functions)
- `lib/data/repositories/offline_mutation_queue.dart` - bounded offline queue
- `lib/presentation/screens/reports/reports_screen.dart` - full filter UI
