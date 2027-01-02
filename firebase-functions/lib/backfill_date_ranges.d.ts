import * as functions from 'firebase-functions';
/**
 * Backfill function to populate periodStart and periodEnd for existing transactions.
 * These fields are needed for more precise financial reporting and partitioning.
 *
 * Callable function - can be invoked from client or console.
 */
export declare const backfillTransactionDateRanges: functions.HttpsFunction & functions.Runnable<any>;
/**
 * Backfill ALL transactions across ALL users (admin only).
 * Use with caution - this will process all transactions in the database.
 */
export declare const backfillAllTransactionDateRanges: functions.HttpsFunction & functions.Runnable<any>;
