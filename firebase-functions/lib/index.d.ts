import * as functions from 'firebase-functions';
import { rebuildMonthlyLedger, rebuildLedgersInRange, formatPeriod } from './ledger_rollup';
import { sendFcmToToken, calculatePendingDues, fcmRentReminders, fcmCleanupTokens, sendFcmRentReminder, removeAllFcmTokens } from './fcm_notifications';
import { recordSecurityDepositRefund } from './security_deposit';
import { recordExitMeterPhoto } from './record_exit_meter_photo';
import { rollbackMonthlyLedger } from './ledger_rollup';
import { rollbackLedger } from './rollback_ledger';
import { backfillTransactionDateRanges, backfillAllTransactionDateRanges } from './backfill_date_ranges';
export { fcmRentReminders, fcmCleanupTokens, sendFcmRentReminder, removeAllFcmTokens, recordSecurityDepositRefund, recordExitMeterPhoto, rollbackLedger };
export { backfillTransactionDateRanges, backfillAllTransactionDateRanges };
/**
 * Scheduled function to run on the 1st of every month at 02:00 UTC
 * to rebuild the previous month's ledger.
 *
 * This is the authoritative source for monthly financial reports.
 *
 * Enhanced version with:
 * - Proper progress tracking via run log documents
 * - Batched processing for reliability
 * - Idempotent execution (skips if ledger already up-to-date)
 * - Rollback support for error recovery
 * - Per-user ledger version history
 * - Retry support for transient failures
 */
export declare const monthlyLedgerRollup: functions.CloudFunction<unknown>;
/**
 * Trigger: rebuild ledger when a transaction is created/updated/deleted.
 * Handles changes to billingPeriod for create/update/delete.
 */
export declare const onTransactionChange: functions.CloudFunction<functions.Change<functions.firestore.DocumentSnapshot>>;
/**
 * Trigger: rebuild ledger when a tenant is added/updated.
 * This may change pending dues calculations.
 */
export declare const onTenantChange: functions.CloudFunction<functions.Change<functions.firestore.DocumentSnapshot>>;
/**
 * Manual callable function for admins to rebuild a specific period.
 * Includes idempotency check and rollback capability.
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
    recordSecurityDepositRefund: functions.HttpsFunction & functions.Runnable<any>;
    recordExitMeterPhoto: functions.HttpsFunction & functions.Runnable<any>;
    rollbackMonthlyLedger: typeof rollbackMonthlyLedger;
    rollbackLedger: functions.HttpsFunction & functions.Runnable<any>;
    backfillTransactionDateRanges: functions.HttpsFunction & functions.Runnable<any>;
    backfillAllTransactionDateRanges: functions.HttpsFunction & functions.Runnable<any>;
};
