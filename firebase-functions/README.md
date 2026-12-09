# Rent Ledger - Cloud Functions

Cloud Functions for monthly ledger rollups and FCM notifications.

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

#### `fcmRentReminders`
Sends FCM push notifications for rent due reminders.

- **Cron**: `0 6 1,5,10,15,30 * *` (runs at 06:00 on the 1st, 5th, 10th, 15th, and 30th)
- **Timezone**: Asia/Kolkata
- **Purpose**: Push notifications to landlords with pending dues
- **Behavior**:
  - Only sends to users who have enabled notifications and set a matching `rentReminderDay`
  - Calculates pending dues for all active tenants
  - Sends to all registered FCM device tokens

#### `fcmCleanupTokens`
Cleans up expired device tokens.

- **Cron**: `0 3 * * *` (runs daily at 03:00)
- **Timezone**: Asia/Kolkata
- **Purpose**: Removes device tokens not used in 30+ days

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

#### `sendFcmRentReminder(data: { tenantId: string, propertyId: string, amount: number, period?: string })`
Send an immediate FCM rent reminder notification.

- **Parameters**:
  - `tenantId` (string): Tenant identifier
  - `propertyId` (string): Property identifier
  - `amount` (number): Amount owed
  - `period` (string, optional): Billing period
- **Returns**: `{ success: boolean, reason?: string, notificationsSent?: number }`
- **Purpose**: Allows the app to send instant reminders when the user taps "Remind"

### Data Model

#### Device Tokens Collection
Path: `users/{uid}/devices/{token}`

```typescript
interface DeviceTokenData {
  token: string;           // FCM registration token
  platform: 'android' | 'ios';
  createdAt: Timestamp;    // When the token was registered
  lastUsedAt?: Timestamp;  // Last time a notification was sent to this token
}
```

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

The Cloud Functions serve as the **source of truth** for monthly ledger data and provide FCM push notifications.

1. When a transaction occurs, the `onTransactionChange` trigger fires
2. The function queries all relevant transactions for the affected period
3. Aggregates income, expenses, and property breakdowns
4. Writes the consolidated `MonthlyLedger` document

## FCM Notification Flow

1. User enables notifications and sets a `rentReminderDay` (1, 5, 10, 15, or 30)
2. Device tokens are stored in `users/{uid}/devices`
3. The `fcmRentReminders` function runs on the 1st, 5th, 10th, 15th, and 30th at 6:00 AM IST
4. For each user, it:
   - Checks if notifications are enabled and the reminder day matches
   - Calculates pending dues for all active tenants
   - Sends a formatted notification to all registered device tokens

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
```

## Implementation Notes

### Device Token Registration
The Flutter app should register FCM tokens and store them in `users/{uid}/devices`. The token document should include:
- `token`: The FCM registration token
- `platform`: `'android'` or `'ios'`
- `createdAt`: Server timestamp when the token was first registered

### Notification Content
- Title: "Rent due reminder"
- Body: Format varies based on reminder day and number of tenants
- Data payload: Contains `click_action`, `rental_period`, `tenant_count`, `total_due`

### Error Handling
 - Tokens that fail to deliver are logged and cleaned up after 30 days of non-use. Non-use means no successful notifications have been sent for 30+ days (lastUsedAt timestamp is older than 30 days). This includes tokens with revoked permissions or those that consistently fail to deliver.
- Functions continue processing even if individual notifications fail

## Recent Improvements

### FCM Notification Service Enhancements (Latest)

The FCM notification service has been improved with:

- Added `sendFcmBatch()` function for efficient batch message sending
- Added `FCM_CONFIG` constants for centralized configuration
- Added `FcmSendResult` interface for batch send results
- Improved error messages with proper error handling
- Added tenant-specific notification support via `sendFcmRentReminder` callable function

### Testing

All notification functions are covered by unit tests:
- `DeviceTokenData` interface validation
- `calculatePendingDues()` for various scenarios
- FCM message structure validation

### Configuration

Update `.env` file with:
```bash
# FCM Configuration
FCM_SERVER_KEY=your_server_key  # Optional: for HTTP v1 API
```

### Deployment

Deploy only the notification functions:
```bash
firebase deploy --only functions
```

### Monitoring

Check function logs:
```bash
firebase functions:log --only fcmRentReminders,fcmCleanupTokens,sendFcmRentReminder
```
