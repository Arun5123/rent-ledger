"use strict";
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __setModuleDefault = (this && this.__setModuleDefault) || (Object.create ? (function(o, v) {
    Object.defineProperty(o, "default", { enumerable: true, value: v });
}) : function(o, v) {
    o["default"] = v;
});
var __importStar = (this && this.__importStar) || (function () {
    var ownKeys = function(o) {
        ownKeys = Object.getOwnPropertyNames || function (o) {
            var ar = [];
            for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k)) ar[ar.length] = k;
            return ar;
        };
        return ownKeys(o);
    };
    return function (mod) {
        if (mod && mod.__esModule) return mod;
        var result = {};
        if (mod != null) for (var k = ownKeys(mod), i = 0; i < k.length; i++) if (k[i] !== "default") __createBinding(result, mod, k[i]);
        __setModuleDefault(result, mod);
        return result;
    };
})();
Object.defineProperty(exports, "__esModule", { value: true });
exports.testExports = exports.rebuildLedgersBatch = exports.rebuildLedgerForPeriod = exports.onTenantChange = exports.onTransactionChange = exports.monthlyLedgerRollup = exports.backfillAllTransactionDateRanges = exports.backfillTransactionDateRanges = exports.rollbackLedger = exports.recordExitMeterPhoto = exports.recordSecurityDepositRefund = exports.removeAllFcmTokens = exports.sendFcmRentReminder = exports.fcmCleanupTokens = exports.fcmRentReminders = void 0;
const functions = __importStar(require("firebase-functions"));
const admin = __importStar(require("firebase-admin"));
const ledger_rollup_1 = require("./ledger_rollup");
const types_1 = require("./types");
const fcm_notifications_1 = require("./fcm_notifications");
Object.defineProperty(exports, "fcmRentReminders", { enumerable: true, get: function () { return fcm_notifications_1.fcmRentReminders; } });
Object.defineProperty(exports, "fcmCleanupTokens", { enumerable: true, get: function () { return fcm_notifications_1.fcmCleanupTokens; } });
Object.defineProperty(exports, "sendFcmRentReminder", { enumerable: true, get: function () { return fcm_notifications_1.sendFcmRentReminder; } });
Object.defineProperty(exports, "removeAllFcmTokens", { enumerable: true, get: function () { return fcm_notifications_1.removeAllFcmTokens; } });
const security_deposit_1 = require("./security_deposit");
Object.defineProperty(exports, "recordSecurityDepositRefund", { enumerable: true, get: function () { return security_deposit_1.recordSecurityDepositRefund; } });
const record_exit_meter_photo_1 = require("./record_exit_meter_photo");
Object.defineProperty(exports, "recordExitMeterPhoto", { enumerable: true, get: function () { return record_exit_meter_photo_1.recordExitMeterPhoto; } });
const ledger_rollup_2 = require("./ledger_rollup");
const rollback_ledger_1 = require("./rollback_ledger");
Object.defineProperty(exports, "rollbackLedger", { enumerable: true, get: function () { return rollback_ledger_1.rollbackLedger; } });
const backfill_date_ranges_1 = require("./backfill_date_ranges");
Object.defineProperty(exports, "backfillTransactionDateRanges", { enumerable: true, get: function () { return backfill_date_ranges_1.backfillTransactionDateRanges; } });
Object.defineProperty(exports, "backfillAllTransactionDateRanges", { enumerable: true, get: function () { return backfill_date_ranges_1.backfillAllTransactionDateRanges; } });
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
exports.monthlyLedgerRollup = functions.pubsub
    .schedule('0 2 1 * *')
    .timeZone('Asia/Kolkata')
    .onRun(async () => {
    const now = new Date();
    const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    const period = (0, ledger_rollup_1.formatPeriod)(lastMonth);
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
        const ownerIds = new Set();
        propertiesSnap.forEach((doc) => {
            const data = doc.data();
            if (data.ownerId)
                ownerIds.add(data.ownerId);
        });
        const ownerArray = Array.from(ownerIds);
        const totalUsers = ownerArray.length;
        await runLogRef.update({
            totalUsers,
            messages: admin.firestore.FieldValue.arrayUnion(`Found ${totalUsers} active owners with properties`),
        });
        console.log(`[Rollup] Found ${totalUsers} active owners to process`);
        // Process in batches for reliability
        const BATCH_SIZE = 50;
        let successCount = 0;
        let failCount = 0;
        let skippedCount = 0;
        const failedUserIds = [];
        const versionsProcessed = [];
        for (let i = 0; i < ownerArray.length; i += BATCH_SIZE) {
            const batch = ownerArray.slice(i, i + BATCH_SIZE);
            const batchPromises = batch.map(async (uid) => {
                try {
                    // Check if user document exists and has data
                    const userSnap = await db.doc(types_1.fsPaths.user(uid)).get();
                    if (!userSnap.exists) {
                        console.log(`[Rollup] Skipping ${uid}: user document not found`);
                        return { uid, status: 'skipped', reason: 'user_not_found' };
                    }
                    const ledger = await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, uid, period);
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
                }
                catch (error) {
                    console.error(`[Rollup] Failed ${uid}:`, error);
                    return { uid, status: 'failed', error: String(error) };
                }
            });
            const results = await Promise.allSettled(batchPromises);
            for (const result of results) {
                if (result.status === 'fulfilled') {
                    const value = result.value;
                    if (value.status === 'failed') {
                        failCount++;
                        failedUserIds.push(value.uid);
                    }
                    else if (value.status === 'skipped') {
                        skippedCount++;
                    }
                    else {
                        successCount++;
                        if (value.version) {
                            versionsProcessed.push(value.version);
                        }
                    }
                }
                else {
                    // Rejected promise - treat as failure
                    failCount++;
                    console.error(`[Rollup] Batch promise rejected:`, result.reason);
                }
            }
            // Update progress in run log
            await runLogRef.update({
                successful: successCount,
                failed: failCount,
                skipped: skippedCount,
                failedUserIds: admin.firestore.FieldValue.arrayUnion(...failedUserIds),
                versionsProcessed: admin.firestore.FieldValue.arrayUnion(...versionsProcessed),
                messages: admin.firestore.FieldValue.arrayUnion(`Batch ${Math.floor(i / BATCH_SIZE) + 1}/${Math.ceil(totalUsers / BATCH_SIZE)}: ${successCount} success, ${failCount} failed, ${skippedCount} skipped`),
            });
            // Small delay between batches to avoid thundering herd
            if (i + BATCH_SIZE < ownerArray.length) {
                await new Promise((resolve) => setTimeout(resolve, 500));
            }
        }
        // Final update
        await runLogRef.update({
            status: 'completed',
            successful: successCount,
            failed: failCount,
            skipped: skippedCount,
            failedUserIds: admin.firestore.FieldValue.arrayUnion(...failedUserIds),
            versionsProcessed: admin.firestore.FieldValue.arrayUnion(...versionsProcessed),
            completedAt: admin.firestore.FieldValue.serverTimestamp(),
            messages: admin.firestore.FieldValue.arrayUnion(`Rollup completed: ${successCount} success, ${failCount} failed, ${skippedCount} skipped`),
        });
        console.log(`[Rollup] Completed: ${successCount} success, ${failCount} failed, ${skippedCount} skipped`);
        return null;
    }
    catch (error) {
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
exports.onTransactionChange = functions.firestore
    .document('users/{uid}/properties/{propertyId}/transactions/{transactionId}')
    .onWrite(async (change, context) => {
    const { uid, propertyId, transactionId } = context.params;
    const beforeData = change.before.data();
    const afterData = change.after.data();
    // Collect all affected billing periods
    const periodsToRebuild = new Set();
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
    let ownerId = uid;
    if (afterData?.ownerId) {
        ownerId = afterData.ownerId;
    }
    else if (beforeData?.ownerId) {
        ownerId = beforeData.ownerId;
    }
    else {
        const propertySnap = await db
            .doc(types_1.fsPaths.property(uid, propertyId))
            .get();
        if (!propertySnap.exists)
            return null;
        ownerId = propertySnap.data()?.ownerId || uid;
    }
    // Queue rebuilds for each affected period
    for (const period of Array.from(periodsToRebuild)) {
        await new Promise((resolve) => setTimeout(resolve, 100));
        try {
            // Idempotency: the rebuild function will skip if already up-to-date
            await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, ownerId, period);
            console.log(`Rebuilt ledger for ${ownerId}/${period} due to transaction ${transactionId}`);
        }
        catch (error) {
            console.error(`Failed to rebuild ledger for ${ownerId}/${period}:`, error);
        }
    }
    return null;
});
/**
 * Trigger: rebuild ledger when a tenant is added/updated.
 * This may change pending dues calculations.
 */
exports.onTenantChange = functions.firestore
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
    const currentPeriod = (0, ledger_rollup_1.formatPeriod)(now);
    try {
        await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, uid, currentPeriod);
        console.log(`Rebuilt ${uid}/${currentPeriod} due to tenant update`);
    }
    catch (error) {
        console.error('Failed to rebuild ledger:', error);
    }
    return null;
});
/**
 * Manual callable function for admins to rebuild a specific period.
 * Includes idempotency check and rollback capability.
 */
exports.rebuildLedgerForPeriod = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to rebuild ledgers');
    }
    const { uid } = context.auth;
    const { period } = data;
    if (!period || typeof period !== 'string') {
        throw new functions.https.HttpsError('invalid-argument', 'Must provide a valid period string (YYYY-MM)');
    }
    try {
        (0, ledger_rollup_1.parsePeriod)(period);
    }
    catch {
        throw new functions.https.HttpsError('invalid-argument', 'Period must be in YYYY-MM format');
    }
    try {
        const ledger = await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, uid, period);
        const isIdempotent = ledger === null;
        return {
            success: !isIdempotent,
            period,
            ledger: isIdempotent ? null : ledger,
            idempotent: isIdempotent,
        };
    }
    catch (error) {
        console.error(`Manual rebuild failed for ${uid}/${period}:`, error);
        throw new functions.https.HttpsError('internal', `Failed to rebuild ledger: ${error}`);
    }
});
/**
 * Callable function to rebuild ledgers for a date range.
 */
exports.rebuildLedgersBatch = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to rebuild ledgers');
    }
    const { uid } = context.auth;
    const { firstPeriod, lastPeriod } = data;
    if (!firstPeriod || !lastPeriod) {
        throw new functions.https.HttpsError('invalid-argument', 'Must provide firstPeriod and lastPeriod');
    }
    try {
        const results = await (0, ledger_rollup_1.rebuildLedgersInRange)(db, uid, firstPeriod, lastPeriod);
        return {
            success: true,
            periodsRebuilt: results,
            count: results.length,
        };
    }
    catch (error) {
        console.error(`Batch rebuild failed for ${uid}:`, error);
        throw new functions.https.HttpsError('internal', `Failed to batch rebuild: ${error}`);
    }
});
// Export the Firestore change handlers for testing
exports.testExports = {
    rebuildMonthlyLedger: ledger_rollup_1.rebuildMonthlyLedger,
    rebuildLedgersInRange: ledger_rollup_1.rebuildLedgersInRange,
    formatPeriod: ledger_rollup_1.formatPeriod,
    sendFcmToToken: fcm_notifications_1.sendFcmToToken,
    calculatePendingDues: fcm_notifications_1.calculatePendingDues,
    fcmRentReminders: fcm_notifications_1.fcmRentReminders,
    fcmCleanupTokens: fcm_notifications_1.fcmCleanupTokens,
    sendFcmRentReminder: fcm_notifications_1.sendFcmRentReminder,
    removeAllFcmTokens: fcm_notifications_1.removeAllFcmTokens,
    recordSecurityDepositRefund: security_deposit_1.recordSecurityDepositRefund,
    recordExitMeterPhoto: record_exit_meter_photo_1.recordExitMeterPhoto,
    rollbackMonthlyLedger: ledger_rollup_2.rollbackMonthlyLedger,
    rollbackLedger: rollback_ledger_1.rollbackLedger,
    backfillTransactionDateRanges: backfill_date_ranges_1.backfillTransactionDateRanges,
    backfillAllTransactionDateRanges: backfill_date_ranges_1.backfillAllTransactionDateRanges,
};
//# sourceMappingURL=index.js.map