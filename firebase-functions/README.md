# Rent Ledger - Cloud Functions

Cloud Functions for monthly ledger rollups and data aggregation.

## Setup

1. Install Firebase CLI (if not already installed):
   ```bash
   npm install -g firebase-tools
   ```

2. Install dependencies:
   ```bash
   npm install
   ```

3. Login to Firebase:
   ```bash
   firebase login
   ```

4. Use the correct project:
   ```bash
   firebase use rentledger-prod-a1b2c
   ```

## Available Functions

### Scheduled Functions

#### `monthlyLedgerRollup`
Runs on the 1st of every month at 02:00 IST to rebuild the previous month's ledger.

- **Cron**: `0 2 1 * *` (runs at 02:00 on the 1st)
- **Timezone**: Asia/Kolkata
- **Purpose**: Authoritative monthly ledger aggregation

### Firestore Triggers

#### `onTransactionChange`
Triggers when a transaction is created, updated, or deleted.

- **Path**: `users/{uid}/properties/{propertyId}/transactions/{transactionId}`
- **Purpose**: Keep monthly ledgers eventually consistent

#### `onTenantChange`
Triggers when a tenant is added or updated.

- **Path**: `users/{uid}/properties/{propertyId}/tenants/{tenantId}`
- **Purpose**: Recalculate pending dues when tenant status changes

### Callable Functions

#### `rebuildLedgerForPeriod(data: { period: string })`
Manually rebuild a specific period.

- **Parameter**: `period` (string, format: `YYYY-MM`)
- **Returns**: `{ success: boolean, period: string, ledger: MonthlyLedgerData }`

#### `rebuildLedgersBatch(data: { firstPeriod: string, lastPeriod: string })`
Rebuild ledgers for a date range (useful for backfilling).

- **Parameters**: 
  - `firstPeriod` (string, format: `YYYY-MM`)
  - `lastPeriod` (string, format: `YYYY-MM`)
- **Returns**: `{ success: boolean, periodsRebuilt: string[], count: number }`

## Development

### Running emulators locally:
```bash
firebase emulators:start --only functions,firestore
```

### Deploying:
```bash
firebase deploy --only functions
```

### Running tests:
```bash
npm test
# or with Jest
npx jest
```

## Architecture

The Cloud Functions serve as the **source of truth** for monthly ledger data.

1. When a transaction occurs, the `onTransactionChange` trigger fires
2. The function queries all relevant transactions for the affected period
3. Aggregates income, expenses, and property breakdowns
4. Writes the consolidated `MonthlyLedger` document

## Data Model

### MonthlyLedger Document Structure

```
users/{uid}/monthly_ledgers/{period}
```

Where `period` is `YYYY-MM` format:
- `totalRentCollected`: Sum of all rent payments
- `totalMaintenanceCollected`: Sum of all maintenance fees
- `totalEbCollected`: Sum of all electricity bills
- `totalOtherIncome`: Advances, other fees, etc.
- `totalExpensesIncurred`: Property expenses, waivers as positive amounts
- `pendingDues`: Rent/maintenance expected but not collected
- `pendingTenantCount`: Number of tenants with pending dues
- `propertyBreakdown`: Per-property aggregated summary
- `transactionCount`: Total transactions in the period
- `updatedAt`: Last update timestamp
