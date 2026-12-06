# Rent Ledger - Data Models Reference

## Property

```dart
Property({
  propertyId: String,
  propertyName: String,
  address: String,
  city: String,
  pincode?: String,
  type: PropertyType,              // APARTMENT, INDEPENDENT_HOUSE, COMMERCIAL, OTHER
  currentStatus: PropertyStatus,   // VACANT, OCCUPIED, UNDER_MAINTENANCE
  activeTenantId?: String,
  activeTenantName?: String,
  baseRent: double,
  baseMaintenance: double,
  electricityBillingType: ElectricityBillingType,  // SUB_METER, FIXED, DIRECT_EB
  currentEbMeterReading: double,
  ratePerUnit: double,
  fixedEbAmount: double,
  notes?: String,
  photos: List<String>,
  isArchived: boolean,
  createdAt: DateTime,
  updatedAt: DateTime,
})
```

**Derived:**
- `isOccupied` → `currentStatus == OCCUPIED`
- `isVacant` → `currentStatus == VACANT`
- `monthlyPotentialRent` → `baseRent + baseMaintenance`

## Tenant

```dart
Tenant({
  tenantId: String,
  propertyId: String,
  ownerId: String,
  name: String,
  phone: String,
  email?: String,
  idProofUrl?: String,
  documents: List<TenantDocument>,
  advanceDepositAmount: double,
  rentOverride?: double,
  maintenanceOverride?: double,
  leaseStartDate: DateTime,
  leaseEndDate?: DateTime,
  status: TenantStatus,            // ACTIVE, EXITED, NOTICE_GIVEN
  exitDetails?: TenantExitDetails,
  createdAt: DateTime,
  updatedAt: DateTime,
})
```

**Derived:**
- `isActive` → `status == ACTIVE`
- `isExited` → `status == EXITED`
- `isOnNotice` → `status == NOTICE_GIVEN`
- `rentFor(baseRent)` → `rentOverride ?? baseRent`
- `maintenanceFor(baseMaintenance)` → `maintenanceOverride ?? baseMaintenance`

## TenantExitDetails (Immutable Settlement Snapshot)

```dart
TenantExitDetails({
  exitedAt: DateTime,
  advanceDeposit: double,
  finalMeterReading: double,
  pendingRent: double,
  pendingMaintenance: double,
  pendingEb: double,
  pendingOther: double,
  deductions: List<Deduction>,
  depositRefunded: double,
  amountDueFromTenant: double,
  amountPaidByTenant: double,
  paymentMethod?: PaymentMethod,
  refundPaymentMethod?: PaymentMethod,
  refundTransactionRef?: String,
  isProRataRent: boolean,
  handoverChecklist: List<String>,
  meterPhotoUrl?: String,
  deductionReason?: String,
  exitStatementUrl?: String,
  notes?: String,
})
```

**Derived:**
- `totalPending` → sum of pending amounts
- `totalDeductions` → sum of deduction amounts
- `netSettlement` → `advanceDeposit - totalPending - totalDeductions`
- `isRefundDue` → `netSettlement > 0`

## LedgerTransaction

```dart
LedgerTransaction({
  transactionId: String,
  propertyId: String,
  ownerId: String,
  tenantId?: String,
  tenantName?: String,
  type: TransactionType,
  category: TransactionCategory,   // INCOME, EXPENSE
  amount: double,
  paymentMethod: PaymentMethod,
  billingPeriod: String,           // "YYYY-MM"
  ebDetails?: EbDetails,
  expenseCategory?: ExpenseCategory,
  meterPhotoUrl?: String,
  notes?: String,
  receiptUrl?: String,
  recordedAt: DateTime,            // Business date
  createdBy: String,
  createdAt: DateTime,
})
```

**Transaction Types (Income):**
- `RENT_PAYMENT`
- `MAINTENANCE_FEE`
- `EB_BILL`
- `WATER_BILL`
- `ADVANCE_DEPOSIT`
- `OTHER_INCOME`

**Transaction Types (Expense):**
- `ADVANCE_REFUND`
- `PROPERTY_EXPENSE`
- `WAIVER` (special - excluded from income)

## EbDetails

```dart
EbDetails({
  previousReading: double,
  currentReading: double,
  unitsConsumed: double,
  unitRate: double,
  amount: double,
  periodStart?: DateTime,
  periodEnd?: DateTime,
  meterPhotoUrl?: String,
})
```

**Factory Methods:**
- `EbDetails.calculate()` - from readings & rate
- `EbDetails.fromTotal()` - from readings & total bill

## MonthlyLedger

```dart
MonthlyLedger({
  period: String,                  // "YYYY-MM"
  year: int,
  month: int,
  totalRentCollected: double,
  totalMaintenanceCollected: double,
  totalEbCollected: double,
  totalOtherIncome: double,
  totalExpensesIncurred: double,
  pendingDues: double,
  pendingTenantCount: int,
  propertyBreakdown: Map<String, PropertyLedgerSummary>,
  transactionCount: int,
  updatedAt: DateTime,
})
```

## SettlementBreakdown (Computed, Not Persisted)

```dart
SettlementBreakdown({
  advanceDeposit: double,
  monthsBilled: int,
  expectedRent: double,
  expectedMaintenance: double,
  expectedEb: double,
  paidRent: double,
  paidMaintenance: double,
  paidEb: double,
  pendingRent: double,
  pendingMaintenance: double,
  pendingEb: double,
  pendingOther: double,
  deductions: List<Deduction>,
  finalMeterReading: double,
  previousMeterReading: double,
  unitsConsumedAtExit: double,
  exitMeterCharge: double,
  rentPerMonth: double,
  maintenancePerMonth: double,
  ratePerUnit: double,
  isProRata: boolean,
  exitMonthDays: int,
  daysInExitMonth: int,
  exitMonthRent: double,
  exitMonthMaintenance: double,
})
```

**Derived:**
- `totalPending` → sum of pending
- `totalDeductions` → sum of deductions
- `netSettlement` → `advanceDeposit - totalPending - totalDeductions`
- `refundDue` → `max(0, netSettlement)`
- `dueFromTenant` → `max(0, -netSettlement)`

## Enums

```dart
enum PropertyType { APARTMENT, INDEPENDENT_HOUSE, COMMERCIAL, OTHER }
enum PropertyStatus { VACANT, OCCUPIED, UNDER_MAINTENANCE }
enum TenantStatus { ACTIVE, EXITED, NOTICE_GIVEN }
enum ElectricityBillingType { SUB_METER, FIXED, DIRECT_EB }
enum TransactionType { RENT_PAYMENT, MAINTENANCE_FEE, EB_BILL, WATER_BILL, ADVANCE_DEPOSIT, ADVANCE_REFUND, PROPERTY_EXPENSE, OTHER_INCOME, WAIVER }
enum TransactionCategory { INCOME, EXPENSE }
enum PaymentMethod { CASH, UPI, BANK_TRANSFER, CHEQUE, CARD, OTHER }
enum ExpenseCategory { MAINTENANCE, REPAIRS, UTILITIES, TAXES, INSURANCE, LEGAL, OTHER }
```
