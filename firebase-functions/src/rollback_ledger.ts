import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';
import { rollbackMonthlyLedger } from './ledger_rollup';

/**
 * Callable function to rollback a monthly ledger to a previous version.
 */
export const rollbackLedger = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Must be authenticated to rollback ledgers',
      );
    }

    const db = admin.firestore();
    const { uid } = context.auth;
    const { period, targetVersion } = data;

    if (!period || typeof period !== 'string') {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide a valid period string (YYYY-MM)',
      );
    }

    if (targetVersion === undefined || typeof targetVersion !== 'number') {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide a target version number',
      );
    }

    try {
      const previousLedger = await rollbackMonthlyLedger(db, uid, period, targetVersion);
      return {
        success: true,
        period,
        previousLedger,
        versionRolledBackTo: targetVersion,
      };
    } catch (error) {
      console.error(`Manual rollback failed for ${uid}/${period}:`, error);
      throw new functions.https.HttpsError(
        'internal',
        `Failed to rollback ledger: ${error}`,
      );
    }
  },
);
