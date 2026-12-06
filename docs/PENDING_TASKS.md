# Rent Ledger - Pending Tasks & Bug Tracking

## Current Status: All Tests Passing ✅
Last updated: 2026-12-06
All 46 tests pass (17 unit + 29 widget tests)

---

## Completed Tasks

- [x] Core domain models (Property, Tenant, LedgerTransaction, etc.)
- [x] LedgerCalculator: Dashboard metrics, tenant dues, monthly rollups
- [x] SettlementCalculator: Exit settlement with pro-rata, EB, deductions
- [x] Firestore repositories with offline fallback
- [x] Riverpod providers for state management
- [x] Transaction entry sheet (rent, maintenance, EB, expenses, waivers)
- [x] Tenant exit wizard (4-step: details, EB, deductions, confirmation)
- [x] Dashboard with pending dues, trends, property status
- [x] Property & tenant management screens
- [x] Reports screen with filtering & export
- [x] Unit tests for calculators & models (17 tests)
- [x] Widget tests for navigation & rendering (29 tests)
- [x] Documentation: ARCHITECTURE.md, DATA_MODELS.md, CALCULATORS.md, PROJECT_SUMMARY.md
- [x] Edge case tests for SettlementCalculator (DIRECT_EB, FIXED, pro-rata, overrides, pendingOther)

---

## Potential Edge Cases Verified (Manual/Integration Testing)

### Rent Collection Flow
- [ ] Tenant onboarding with advance deposit recording
- [ ] Monthly rent collection (full, partial, late)
- [ ] Maintenance fee collection
- [ ] EB bill entry (per-unit and total bill modes)
- [ ] Water bill entry
- [ ] Waiver entry with mandatory notes
- [ ] Expense entry (property expense categories)
- [ ] Receipt attachment (Cloudinary upload)
- [ ] Meter photo attachment for EB bills
- [ ] Billing period picker (different from recorded date)

### Tenant Exit Flow
- [ ] Standard exit with full settlement (refund due)
- [ ] Exit with tenant owing additional payment
- [ ] Exit with deductions (painting, cleaning, repairs)
- [ ] Pro-rata exit month rent
- [ ] Tenancy entirely within one month
- [ ] Notice period shortfall deduction (UI feature)
- [ ] SUB_METER final reading at exit
- [ ] Deposit refund recording (payment method, transaction ref)
- [ ] Tenant pays outstanding dues at exit
- [ ] Post-exit settlement payment recording
- [ ] Handover checklist completion
- [ ] Exit statement PDF generation

### Edge Cases
- [x] Meter replacement (current < previous reading) - handled in EbDetails
- [ ] Archived properties hidden from dashboard
- [ ] Multiple properties, multiple tenants
- [x] Tenant with rent/maintenance overrides
- [x] FIXED electricity billing type
- [x] DIRECT_EB electricity billing type
- [ ] Lease end date in future (NOTICE_GIVEN status)
- [ ] Property status transitions (VACANT → OCCUPIED → VACANT)
- [ ] Offline-first Firestore streams with fallback

### Reports & Export
- [ ] Filter by date range, property, tenant, type, category
- [ ] CSV export
- [ ] PDF export (settlement statement, monthly report)
- [ ] Monthly ledger rollup accuracy

---

## Known Issues / Investigations Needed

### 1. Firestore Indexes
Check `firestore.indexes.json` - ensure all composite indexes are deployed:
- transactions: ownerId + recordedAt + propertyId
- transactions: ownerId + recordedAt + tenantId
- tenants: ownerId + leaseStartDate

### 2. Cloud Function for Monthly Ledger Rollup
The `rollUp()` in LedgerCalculator is client-side. A Cloud Function should be the source of truth for MonthlyLedger documents.

### 3. Settlement Statement PDF
Verify `settlement_statement_pdf.dart` generates correct output for all settlement scenarios.

### 4. Notification Service
Check FCM integration for rent reminders, due notifications.

### 5. Data Migration
If schema changes (e.g., new fields in Tenant), ensure `fromJson` handles missing fields gracefully.

---

## Future Enhancements

### High Priority
- [x] Cloud Function for monthly ledger aggregation
- [ ] Automated rent reminder notifications
- [ ] Multi-device sync testing
- [ ] Offline mutation queue

### Medium Priority
- [ ] Tenant portal (view ledger, pay online)
- [ ] Recurring transaction templates
- [ ] Bank statement import / reconciliation
- [ ] GST-compliant invoice generation

### Low Priority
- [ ] Dark theme polish
- [ ] Analytics dashboard (occupancy rate, collection efficiency)
- [ ] Document management (lease agreements, NOCs)
- [ ] Multi-language support

---

## Test Coverage Summary

### Unit Tests (17)
- **EbDetails.calculate**: 2 tests
- **SettlementCalculator.calculate**: 11 tests
  - Standard settlement with advance covering dues
  - Advance insufficient - tenant owes
  - Pro-rata exit month (full months + partial)
  - Tenancy entirely within one month
  - DIRECT_EB property type
  - FIXED electricity billing type
  - FIXED with pro-rata exit month
  - ratePerUnitOverride
  - pendingOther charges
  - Notice shortfall (not auto-added)
  - Tenant rent/maintenance overrides
- **calculateNoticeShortfall**: 2 tests
- **toExitDetails JSON roundtrip**: 1 test
- **Tenant model**: 3 tests
- **AppException**: 8 tests
- **CommunicationUtils**: 3 tests

### Widget Tests (29)
- Navigation tests: 20
- DashboardScreen rendering: 16
- PropertyDetailScreen: 1
- Pending dues overview: 1

---

## Notes for Next Session

Start from: Run `flutter test` to verify all tests still pass.
Then pick from "Integration Tests Needed" or "Known Issues" above.
