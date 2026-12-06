import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';
import { rebuildMonthlyLedger, rebuildLedgersInRange, formatPeriod } from './ledger_rollup';
import { fsPaths, TransactionType } from './types';

admin.initializeApp();
const db = admin.firestore();

/**
 * Scheduled function to run on the 1st of every month at 02:00 UTC
 * to rebuild the previous month's ledger.
 * 
 * This is the authoritative source for monthly financial reports.
 */
export const monthlyLedgerRollup = functions.pubsub
  .schedule('0 2 1 * *')
  .timeZone('Asia/Kolkata')
  .onRun(async (context) => {
    const now = new Date();
    const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    const period = formatPeriod(lastMonth);

    console.log(`Starting monthly ledger rollup for period ${period}`);

    // Find all users who have data in Firestore
    const usersSnap = await db.collection('users').get();
    const results: { uid: string; period: string; success: boolean }[] = [];

    for (const userDoc of usersSnap.docs) {
      const uid = userDoc.id;
      try {
        const ledger = await rebuildMonthlyLedger(db, uid, period);
        results.push({ uid, period, success: true });
        console.log(`Rebuild successful for user ${uid}: ${ledger?.period}`);
      } catch (error) {
        results.push({ uid, period, success: false });
        console.error(`Rebuild failed for user ${uid}:`, error);
      }
    }

    const successCount = results.filter(r => r.success).length;
    const failCount = results.filter(r => !r.success).length;

    console.log(`Rollup complete: ${successCount} succeeded, ${failCount} failed`);

    return {
      summary: {
        period,
        totalUsers: usersSnap.size,
        successful: successCount,
        failed: failCount,
      },
    };
  });

/**
 * Trigger: rebuild ledger when a transaction is created/updated/deleted.
 * This keeps the monthly ledger eventually consistent.
 */
export const onTransactionChange = functions.firestore
  .document('users/{uid}/properties/{propertyId}/transactions/{transactionId}')
  .onWrite(async (change, context) => {
    const { uid, propertyId, transactionId } = context.params;
    const before = change.before.data();
    const after = change.after.data();

    // Determine if this transaction affects which periods
    const periodsToRebuild = new Set<string>();

    if (before?.billingPeriod) {
      periodsToRebuild.add(before.billingPeriod);
    }
    if (after?.billingPeriod) {
      periodsToRebuild.add(after.billingPeriod);
    }

    if (periodsToRebuild.size === 0) {
      return null;
    }

    // Get the ownerId from the transaction
    let ownerId: string = uid;
    if (after?.ownerId) {
      ownerId = after.ownerId;
    } else if (before?.ownerId) {
      ownerId = before.ownerId;
    } else {
      const propertySnap = await db
        .doc(fsPaths.property(uid, propertyId))
        .get();
      if (!propertySnap.exists) return null;
      ownerId = propertySnap.data()?.ownerId || uid;
    }

    // Queue rebuilds for each affected period
    for (const period of Array.from(periodsToRebuild)) {
      // Use a small delay to batch rapid-fire writes
      await new Promise(resolve => setTimeout(resolve, 100));
      
      try {
        await rebuildMonthlyLedger(db, ownerId, period);
        console.log(`Rebuilt ledger for ${ownerId}/${period} due to transaction ${transactionId}`);
      } catch (error) {
        console.error(`Failed to rebuild ledger for ${ownerId}/${period}:`, error);
      }
    }

    return null;
  });

/**
 * Trigger: rebuild ledger when a tenant is added/updated.
 * This may change pending dues calculations.
 */
export const onTenantChange = functions.firestore
  .document('users/{uid}/properties/{propertyId}/tenants/{tenantId}')
  .onWrite(async (change, context) => {
    const { uid } = context.params;
    const after = change.after.data();

    if (!after) {
      // Tenant deleted - could affect historical ledgers
      return null;
    }

    if (after.status !== 'ACTIVE') {
      // Inactive tenant - no new pending dues
      return null;
    }

    // Get the tenant's lease period and determine current period
    const leaseStart = after.leaseStartDate?.toDate();
    const now = new Date();
    
    if (!leaseStart || leaseStart > now) {
      return null;
    }

    // Get current period
    const currentPeriod = formatPeriod(now);
    
    try {
      await rebuildMonthlyLedger(db, uid, currentPeriod);
      console.log(`Rebuilt ${uid}/${currentPeriod} due to tenant update`);
    } catch (error) {
      console.error(`Failed to rebuild ledger:`, error);
    }

    return null;
  });

/**
 * Manual callable function for admins to rebuild a specific period.
 * Usage: 
 *   const rebuild = functions.https.onCall(...)
 */
export const rebuildLedgerForPeriod = functions.https.onCall(
  async (data, context) => {
    // Verify authenticated
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Must be authenticated to rebuild ledgers'
      );
    }

    const { uid } = context.auth;
    const { period } = data;

    if (!period || typeof period !== 'string') {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide a valid period string (YYYY-MM)'
      );
    }

    // Validate period format
    const parts = period.split('-');
    if (parts.length !== 2) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Period must be in YYYY-MM format'
      );
    }

    const [yearStr, monthStr] = parts;
    const year = parseInt(yearStr, 10);
    const month = parseInt(monthStr, 10);

    if (isNaN(year) || isNaN(month) || month < 1 || month > 12) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Invalid year or month in period'
      );
    }

    try {
      const ledger = await rebuildMonthlyLedger(db, uid, period);
      return {
        success: true,
        period,
        ledger,
      };
    } catch (error) {
      console.error(`Manual rebuild failed for ${uid}/${period}:`, error);
      throw new functions.https.HttpsError(
        'internal',
        `Failed to rebuild ledger: ${error}`
      );
    }
  }
);

/**
 * Callable function to rebuild ledgers for a date range.
 * Useful for backfilling historical data.
 */
export const rebuildLedgersBatch = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Must be authenticated to rebuild ledgers'
      );
    }

    const { uid } = context.auth;
    const { firstPeriod, lastPeriod } = data;

    if (!firstPeriod || !lastPeriod) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide firstPeriod and lastPeriod'
      );
    }

    try {
      const results = await rebuildLedgersInRange(db, uid, firstPeriod, lastPeriod);
      return {
        success: true,
        periodsRebuilt: results,
        count: results.length,
      };
    } catch (error) {
      console.error(`Batch rebuild failed for ${uid}:`, error);
      throw new functions.https.HttpsError(
        'internal',
        `Failed to batch rebuild: ${error}`
      );
    }
  }
);

// Export the Firestore change handlers for testing
export const testExports = {
  rebuildMonthlyLedger,
  rebuildLedgersInRange,
  formatPeriod,
};
