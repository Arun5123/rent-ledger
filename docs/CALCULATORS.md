# Rent Ledger - Calculator Logic Reference

## LedgerCalculator

### buildDashboard()
Aggregates KPIs for the dashboard screen.

**Inputs:**
- `properties`: List<Property>
- `tenants`: List<Tenant>
- `transactions`: List<LedgerTransaction>
- `now`: DateTime (reference date)
- `ledgers`: List<MonthlyLedger> (optional)

**Outputs (DashboardMetrics):**
- `totalProperties`, `occupiedCount`, `vacantCount`, `maintenanceCount`
- `activeTenantCount`
- `incomeThisMonth`, `expensesThisMonth`, `rentCollectedThisMonth`
- `pendingDues`, `pendingTenantCount`
- `lastMonthIncome`
- `trend`: List<TrendPoint> (6 months)
- `duesByTenant`: List<TenantDue> (sorted by due amount desc)

**Logic:**
1. Filters non-archived properties
2. Sums transactions in current month (excludes waivers)
3. Computes dues for each active tenant using `dueForTenant()`
4. Calculates trend from ledgers or raw transactions

### dueForTenant()
Computes expected vs paid position for one tenant across all months from lease start to reference month.

**Key Algorithm:**
1. Returns null if tenant not active or lease hasn't started
2. Iterates each month from lease start to reference month
3. For each month: expected = rent + maintenance + fixed EB (if applicable)
4. Finds payments matching billing period OR recorded in that month
5. Carries forward unpaid dues from previous months
6. Returns `TenantDue` with all periods, expected, paid, due amounts

**Edge Cases Handled:**
- Partial payments (deducts from oldest period first)
- Payments recorded in different month than billing period
- Future lease tenants (no dues)
- Exited tenants (excluded)

### rollUp()
Creates a MonthlyLedger snapshot for a given month (client-side optimistic).

## SettlementCalculator

### calculate(SettlementInput)
Computes full exit settlement breakdown.

**SettlementInput:**
- `property`, `tenant`
- `transactions`: All transactions for this tenant
- `exitDate`: Date tenant vacated
- `finalMeterReading`: Sub-meter reading at exit (SUB_METER only)
- `deductions`: List<Deduction>
- `pendingOther`: Other pending charges
- `ratePerUnitOverride`: Override property rate
- `isProRataExitMonth`: Pro-rate exit month rent
- `noticeDate`: When notice was given
- `requiredNoticeDays`: Required notice period (default 30)

**Algorithm:**

1. **Months Billed**: Inclusive count from lease start to exit date
   - Uses `_inclusiveMonthCount()`: `ceil((exit - start) in months)`

2. **Rent & Maintenance**:
   - If pro-rata exit month: full months × monthly rate + pro-rata for exit days
   - Else: months × monthly rate
   - Handles tenancy entirely within one month

3. **Electricity**:
   - SUB_METER: Billed EBs + (finalReading - property.currentEbMeterReading) × rate
   - FIXED: fixedEbAmount × months (pro-rata for exit month if enabled)
   - DIRECT_EB: 0

4. **Paid Amounts**: Sum of transactions by type (RENT_PAYMENT, MAINTENANCE_FEE, EB_BILL/WATER_BILL)

5. **Pending**: max(0, expected - paid) for each category

5. **Deductions**: Sum of custom deductions

6. **Net Settlement**: advanceDeposit - totalPending - totalDeductions
   - Positive = refund to tenant
   - Negative = tenant owes more

### calculateNoticeShortfall()
Computes notice period shortfall deduction.

**Formula:**
```
daysServed = exitDate.difference(noticeDate).inDays
shortfallDays = max(0, requiredNoticeDays - daysServed)
shortfallRent = shortfallDays × (rentPerMonth / 30)
```

### toExitDetails()
Converts SettlementBreakdown to persistable TenantExitDetails.

**Parameters:**
- `depositRefunded`: boolean
- `refundAmount`: double (if refunded)
- `refundPaymentMethod`, `refundTransactionRef`
- `amountPaidByTenant`, `paymentMethod` (if tenant pays dues)
- `deductionReason`, `handoverChecklist`, `meterPhotoUrl`, `notes`

### EbDetails Calculations

**calculate()**: `(currentReading - previousReading) × unitRate`
- Clamps negative consumption to 0 (meter replacement)
- Returns `isValid = false` if negative

**fromTotal()**: Given total bill amount, derives or uses provided unitRate

## Important Edge Cases

### 1. Meter Replacement / Rollback
```dart
// EbDetails.calculate() handles this:
unitsConsumed = max(0, currentReading - previousReading)
// isValid = false when current < previous
```

### 2. Pro-rata Rent Calculations
- Uses actual days in exit month: `DateTime(year, month + 1, 0).day`
- Exit month days: `exitDate.day`
- Formula: `(monthlyRent / daysInMonth) × exitMonthDays`

### 3. Tenancy Within Single Month
```dart
// leaseStartDate = March 5, exitDate = March 20
// daysOccupied = 16
// rent = (baseRent / 31) × 16
```

### 4. Payment Billing Period vs Recorded Date
- Dashboard: Uses `billingPeriod` to match payments to months
- Fallback: Uses `recordedAt` month if billingPeriod missing
- Allows paying September rent in October with billingPeriod="2026-09"

### 5. Carried-forward Dues
- `dueForTenant()` tracks all unpaid months from lease start
- Shows `duePeriods` list (e.g., ["2026-09", "2026-10"])
- Payments applied to oldest period first

### 6. Notice Period Shortfall
- Only applies when `noticeDate` provided and `requiredNoticeDays > 0`
- Added as deduction in settlement
- Standard 30-day notice default

### 7. SUB_METER EB at Exit
- Final reading - property.currentEbMeterReading = units consumed at exit
- Charged at property.ratePerUnit (or override)
- Added to expected EB alongside previously billed amounts
- Property's currentEbMeterReading updated to final reading for next tenant

## Testing Coverage

Key test scenarios in `test/settlement_calculator_test.dart`:
- Standard settlement with advance covering dues
- Advance insufficient - tenant owes
- Deductions reducing refund
- Pro-rata exit month (full months + partial)
- Tenancy entirely within one month
- Notice shortfall calculation
- JSON serialization roundtrip

Key test scenarios in `test/ledger_calculator_test.dart`:
- No payments → full due
- Partial payment → remaining due
- Full payment → no due (null)
- Carried dues from previous months
- Payment with billingPeriod clears specific month
- Multiple unpaid months aggregated
- Future tenant → no dues
- Exited tenant → excluded
