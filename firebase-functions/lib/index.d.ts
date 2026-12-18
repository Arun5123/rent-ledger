import * as functions from 'firebase-functions';
import { rebuildMonthlyLedger, rebuildLedgersInRange, formatPeriod } from './ledger_rollup';
import { sendFcmToToken, calculatePendingDues, fcmRentReminders, fcmCleanupTokens, sendFcmRentReminder, removeAllFcmTokens } from './fcm_notifications';
export { fcmRentReminders, fcmCleanupTokens, sendFcmRentReminder, removeAllFcmTokens };
/**
 * Scheduled function to run on the 1st of every month at 02:00 UTC
 * to rebuild the previous month's ledger.
 *
 * This is the authoritative source for monthly financial reports.
 *
 * Enhanced version with:
 * - Proper progress tracking via run log documents
 * - Batched processing for reliability
 * - Idempotent execution
 * - Retry support for transient failures
 */
export declare const monthlyLedgerRollup: functions.CloudFunction<unknown>;
/**
 * Trigger: rebuild ledger when a transaction is created/updated/deleted.
 */
export declare const onTransactionChange: functions.CloudFunction<functions.Change<functions.firestore.DocumentSnapshot>>;
/**
 * Trigger: rebuild ledger when a tenant is added/updated.
 * This may change pending dues calculations.
 */
export declare const onTenantChange: functions.CloudFunction<functions.Change<functions.firestore.DocumentSnapshot>>;
/**
 * Manual callable function for admins to rebuild a specific period.
 */
export declare const rebuildLedgerForPeriod: functions.HttpsFunction & functions.Runnable<any>;
/**
 * Callable function to rebuild ledgers for a date range.
 */
export declare const rebuildLedgersBatch: functions.HttpsFunction & functions.Runnable<any>;
export declare const testExports: {
    rebuildMonthlyLedger: typeof rebuildMonthlyLedger;
    rebuildLedgersInRange: typeof rebuildLedgersInRange;
    formatPeriod: typeof formatPeriod;
    sendFcmToToken: typeof sendFcmToToken;
    calculatePendingDues: typeof calculatePendingDues;
    fcmRentReminders: functions.CloudFunction<unknown>;
    fcmCleanupTokens: functions.CloudFunction<unknown>;
    sendFcmRentReminder: functions.HttpsFunction & functions.Runnable<any>;
    removeAllFcmTokens: functions.HttpsFunction & functions.Runnable<any>;
};
