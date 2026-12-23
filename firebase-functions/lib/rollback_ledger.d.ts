import * as functions from 'firebase-functions';
/**
 * Callable function to rollback a monthly ledger to a previous version.
 */
export declare const rollbackLedger: functions.HttpsFunction & functions.Runnable<any>;
