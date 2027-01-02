import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';
import {
  rebuildMonthlyLedger,
  rebuildLedgersInRange,
  formatPeriod,
  parsePeriod,
} from './ledger_rollup';
import { fsPaths } from './types';
import {
  sendFcmToToken,
  calculatePendingDues,
  fcmRentReminders,
  fcmCleanupTokens,
  sendFcmRentReminder,
  removeAllFcmTokens,
} from './fcm_notifications';
import { recordSecurityDepositRefund } from './security_deposit';
import { recordExitMeterPhoto } from './record_exit_meter_photo';
import { rollbackMonthlyLedger } from './ledger_rollup';
import { rollbackLedger } from './rollback_ledger';
import { backfillTransactionDateRanges, backfillAllTransactionDateRanges } from './backfill_date_ranges';

export { fcmRentReminders, fcmCleanupTokens, sendFcmRentReminder, removeAllFcmTokens, recordSecurityDepositRefund, recordExitMeterPhoto, rollbackLedger };
export { backfillTransactionDateRanges, backfillAllTransactionDateRanges };

admin.initializeApp();
const db = admin.firestore();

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
export const monthlyLedgerRollup = functions.pubsub
  .schedule('0 2 1 * *')
  .timeZone('Asia/Kolkata')
  .onRun(async () => {
    const now = new Date();
    const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    const period = formatPeriod(lastMonth);

    // Create run log document for tracking
    const runId = `rollup_${Date.now()}`;
    const runLogRef = db.collection('rollup_logs').doc(runId);

    await runLogRef.set({
      executionId: runId,
      period,
      status: 'running',
      startedAt: admin.firestore.FieldValue.serverTimestamp(),
      totalUsers: 0,
      successful: 0,
      failed: 0,
      skipped: 0,
      failedUserIds: [],
      versionsProcessed: [],
      messages: [],
    });

    console.log(`[Rollup] Starting monthly ledger rollup for period ${period}`);

    try {
      // Find all owners who have properties (not all users)
      // This is more efficient and accurate
      const propertiesSnap = await db
        .collectionGroup('properties')
        .where('isArchived', '==', false)
        .select('ownerId')
        .get();

      const ownerIds = new Set<string>();
      propertiesSnap.forEach((doc) => {
        const data = doc.data() as { ownerId?: string };
        if (data.ownerId) ownerIds.add(data.ownerId);
      });

      const ownerArray = Array.from(ownerIds);
      const totalUsers = ownerArray.length;

      await runLogRef.update({
        totalUsers,
        messages: admin.firestore.FieldValue.arrayUnion(
          `Found ${totalUsers} active owners with properties`,
        ),
      });

      console.log(`[Rollup] Found ${totalUsers} active owners to process`);

      // Process in batches for reliability
      const BATCH_SIZE = 50;

      let successCount = 0;
      let failCount = 0;
      let skippedCount = 0;

      for (let i = 0; i < ownerArray.length; i += BATCH_SIZE) {
        const batch = ownerArray.slice(i, i + BATCH_SIZE);

        const batchPromises = batch.map(async (uid) => {
          try {
            // Check if user document exists and has data
            const userSnap = await db.doc(fsPaths.user(uid)).get();
            if (!userSnap.exists) {
              console.log(`[Rollup] Skipping ${uid}: user document not found`);
              return { uid, status: 'skipped', reason: 'user_not_found' };
            }

            const ledger = await rebuildMonthlyLedger(db, uid, period);

            if (ledger === null) {
              // This was an idempotency skip (ledger already current)
              return { uid, status: 'skipped' };
            }

            // Store version for potential rollback
            await db.collection('rollup_logs').add({
              period,
              version: (await db.collection('rollup_logs')
                .where('period', '==', period)
                .count()
                .get()).data()?.count || 0 + 1,
              action: 'save',
              uid,
              timestamp: admin.firestore.FieldValue.serverTimestamp(),
            });

            return { uid, status: 'success', version: Date.now().toString() };
          } catch (error) {
            console.error(`[Rollup] Failed ${uid}:`, error);
            return { uid, status: 'failed', error: String(error) };
          }
        });

        const results = await Promise.allSettled(batchPromises);

        // Track only new items from this batch to avoid duplicates
        const batchFailedUserIds: string[] = [];
        const batchVersionsProcessed: string[] = [];

        for (const result of results) {
          if (result.status === 'fulfilled') {
            const value = result.value;

            if (value.status === 'failed') {
              failCount++;
              batchFailedUserIds.push(value.uid);
            } else if (value.status === 'skipped') {
              skippedCount++;
            } else {
              successCount++;
              if (value.version) {
                batchVersionsProcessed.push(value.version);
              }
            }
          } else {
            // Rejected promise - treat as failure
            failCount++;
            console.error('[Rollup] Batch promise rejected:', result.reason);
          }
        }

        // Update progress in run log - only add new items from this batch
        await runLogRef.update({
          successful: successCount,
          failed: failCount,
          skipped: skippedCount,
          failedUserIds: admin.firestore.FieldValue.arrayUnion(...batchFailedUserIds),
          versionsProcessed: admin.firestore.FieldValue.arrayUnion(...batchVersionsProcessed),
          messages: admin.firestore.FieldValue.arrayUnion(
            `Batch ${Math.floor(i / BATCH_SIZE) + 1}/${Math.ceil(totalUsers / BATCH_SIZE)}: ${successCount} success, ${failCount} failed, ${skippedCount} skipped`,
          ),
        });

        // Small delay between batches to avoid thundering herd
        if (i + BATCH_SIZE < ownerArray.length) {
          await new Promise((resolve) => setTimeout(resolve, 500));
        }
      }

      // Final update - no need to re-add arrays since they were added per batch
      await runLogRef.update({
        status: 'completed',
        successful: successCount,
        failed: failCount,
        skipped: skippedCount,
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        messages: admin.firestore.FieldValue.arrayUnion(
          `Rollup completed: ${successCount} success, ${failCount} failed, ${skippedCount} skipped`,
        ),
      });

      console.log(
        `[Rollup] Completed: ${successCount} success, ${failCount} failed, ${skippedCount} skipped`,
      );

      return null;
    } catch (error) {
      console.error('[Rollup] Fatal error:', error);
      await runLogRef.update({
        status: 'failed',
        error: String(error),
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      throw error;
    }
  });

/**
 * Trigger: rebuild ledger when a transaction is created/updated/deleted.
 * Handles changes to billingPeriod for create/update/delete.
 */
export const onTransactionChange = functions.firestore
  .document('users/{uid}/properties/{propertyId}/transactions/{transactionId}')
  .onWrite(async (change, context) => {
    const { uid, propertyId, transactionId } = context.params;

    const beforeData = change.before.data() as {
      billingPeriod?: string;
      ownerId?: string;
    } | undefined;
    const afterData = change.after.data() as {
      billingPeriod?: string;
      ownerId?: string;
    } | undefined;

    // Collect all affected billing periods
    const periodsToRebuild = new Set<string>();

    // Handle delete: rebuild for the period the transaction belonged to
    if (beforeData?.billingPeriod) {
      periodsToRebuild.add(beforeData.billingPeriod);
    }

    // Handle create/update: rebuild for the period the transaction now belongs to
    if (afterData?.billingPeriod) {
      periodsToRebuild.add(afterData.billingPeriod);
    }

    if (periodsToRebuild.size === 0) {
      console.log('No billing period changes for transaction');
      return null;
    }

    // Get the ownerId from the transaction
    let ownerId: string = uid;
    if (afterData?.ownerId) {
      ownerId = afterData.ownerId;
    } else if (beforeData?.ownerId) {
      ownerId = beforeData.ownerId;
    } else {
      const propertySnap = await db
        .doc(fsPaths.property(uid, propertyId))
        .get();
      if (!propertySnap.exists) return null;
      ownerId = propertySnap.data()?.ownerId || uid;
    }

    // Queue rebuilds for each affected period
    for (const period of Array.from(periodsToRebuild)) {
      await new Promise((resolve) => setTimeout(resolve, 100));

      try {
        // Idempotency: the rebuild function will skip if already up-to-date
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
      return null;
    }

    // Only rebuild for active tenants
    if (after.status !== 'ACTIVE') {
      return null;
    }

    // Only rebuild if lease has started
    const leaseStart = after.leaseStartDate?.toDate();
    const now = new Date();
    if (!leaseStart || leaseStart > now) {
      return null;
    }

    const currentPeriod = formatPeriod(now);
    try {
      await rebuildMonthlyLedger(db, uid, currentPeriod);
      console.log(`Rebuilt ${uid}/${currentPeriod} due to tenant update`);
    } catch (error) {
      console.error('Failed to rebuild ledger:', error);
    }

    return null;
  });

/**
 * Manual callable function for admins to rebuild a specific period.
 * Includes idempotency check and rollback capability.
 */
export const rebuildLedgerForPeriod = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Must be authenticated to rebuild ledgers',
      );
    }

    const { uid } = context.auth;
    const { period } = data;

    if (!period || typeof period !== 'string') {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide a valid period string (YYYY-MM)',
      );
    }

    try {
      parsePeriod(period);
    } catch {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Period must be in YYYY-MM format',
      );
    }

    try {
      const ledger = await rebuildMonthlyLedger(db, uid, period);
      const isIdempotent = ledger === null;
      return {
        success: !isIdempotent,
        period,
        ledger: isIdempotent ? null : ledger,
        idempotent: isIdempotent,
      };
    } catch (error) {
      console.error(`Manual rebuild failed for ${uid}/${period}:`, error);
      throw new functions.https.HttpsError(
        'internal',
        `Failed to rebuild ledger: ${error}`,
      );
    }
  },
);

/**
 * Callable function to rebuild ledgers for a date range.
 */
export const rebuildLedgersBatch = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Must be authenticated to rebuild ledgers',
      );
    }

    const { uid } = context.auth;
    const { firstPeriod, lastPeriod } = data;

    if (!firstPeriod || !lastPeriod) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide firstPeriod and lastPeriod',
      );
    }

    try {
      const results = await rebuildLedgersInRange(
        db,
        uid,
        firstPeriod,
        lastPeriod,
      );
      return {
        success: true,
        periodsRebuilt: results,
        count: results.length,
      };
    } catch (error) {
      console.error(`Batch rebuild failed for ${uid}:`, error);
      throw new functions.https.HttpsError(
        'internal',
        `Failed to batch rebuild: ${error}`,
      );
    }
  },
);

// Export the Firestore change handlers for testing
export const testExports = {
  rebuildMonthlyLedger,
  rebuildLedgersInRange,
  formatPeriod,
  sendFcmToToken,
  calculatePendingDues,
  fcmRentReminders,
  fcmCleanupTokens,
  sendFcmRentReminder,
  removeAllFcmTokens,
  recordSecurityDepositRefund,
  recordExitMeterPhoto,
  rollbackMonthlyLedger,
  rollbackLedger,
  backfillTransactionDateRanges,
  backfillAllTransactionDateRanges,
};
