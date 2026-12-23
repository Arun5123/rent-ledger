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
exports.testExports = exports.rebuildLedgersBatch = exports.rollbackLedger = exports.rebuildLedgerForPeriod = exports.onTenantChange = exports.onTransactionChange = exports.monthlyLedgerRollup = exports.recordSecurityDepositRefund = exports.removeAllFcmTokens = exports.sendFcmRentReminder = exports.fcmCleanupTokens = exports.fcmRentReminders = void 0;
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
        messages: [],
        versionsProcessed: [],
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
        let successCount = 0;
        let failCount = 0;
        let skippedCount = 0;
        const failedUserIds = [];
        const versionsProcessed = [];
        // Process in batches for reliability
        const BATCH_SIZE = 50;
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
                    // Idempotency check: skip if ledger is already up-to-date
                    const ledger = await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, uid, period);
                    if (ledger === null) {
                        // This was an idempotency skip (ledger already current)
                        skippedCount++;
                        versionsProcessed.push(`${uid}:idempotent`);
                        console.log(`[Rollup] Ledger for ${uid}/${period} is already up-to-date, skipping write`);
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
                    console.log(`[Rollup] Rebuild successful for user ${uid}: ${ledger.period}`);
                    return { uid, status: 'success' };
                }
                catch (error) {
                    console.error(`[Rollup] Rebuild failed for user ${uid}:`, error);
                    return { uid, status: 'failed', error: String(error) };
                }
            });
            const batchResults = await Promise.allSettled(batchPromises);
            for (const result of batchResults) {
                if (result.status === 'fulfilled') {
                    const r = result.value;
                    if (r.status === 'success') {
                        successCount++;
                    }
                    else if (r.status === 'skipped') {
                        skippedCount++;
                    }
                    else {
                        failCount++;
                        failedUserIds.push(r.uid);
                    }
                }
                else {
                    failCount++;
                }
            }
            // Update progress
            await runLogRef.update({
                successful: successCount,
                failed: failCount,
                skipped: skippedCount,
                failedUserIds: admin.firestore.FieldValue.arrayUnion(...failedUserIds),
                messages: admin.firestore.FieldValue.arrayUnion(`Processed batch ${Math.floor(i / BATCH_SIZE) + 1}: ${successCount} success, ${failCount} failed, ${skippedCount} skipped`),
                versionsProcessed: admin.firestore.FieldValue.arrayUnion(...versionsProcessed),
            });
            // Small delay to avoid thundering herd
            if (i + BATCH_SIZE < ownerArray.length) {
                await new Promise((resolve) => setTimeout(resolve, 500));
            }
        }
        // Final update to run log
        await runLogRef.update({
            status: 'completed',
            completedAt: admin.firestore.FieldValue.serverTimestamp(),
            successful: successCount,
            failed: failCount,
            skipped: skippedCount,
            messages: admin.firestore.FieldValue.arrayUnion(`Rollup complete: ${successCount} succeeded, ${failCount} failed, ${skippedCount} skipped`),
        });
        console.log('[Rollup] Rollup complete');
    }
    catch (error) {
        console.error('[Rollup] Critical error during rollup:', error);
        await runLogRef.update({
            status: 'failed',
            messages: admin.firestore.FieldValue.arrayUnion(`Critical error: ${error}`),
        });
    }
    return null;
});
/**
 * Trigger: rebuild ledger when a transaction is added/updated.
 * This can affect the monthly ledger balance.
 */
exports.onTransactionChange = functions.firestore
    .document('users/{uid}/properties/{propertyId}/transactions/{transactionId}')
    .onWrite(async (change, context) => {
    const { uid } = context.params;
    const periodsToRebuild = new Set();
    // Identify affected billing periods
    const beforeData = change.before.data();
    const afterData = change.after.data();
    if (beforeData?.billingPeriod) {
        periodsToRebuild.add(beforeData.billingPeriod);
    }
    if (afterData?.billingPeriod) {
        periodsToRebuild.add(afterData.billingPeriod);
    }
    if (periodsToRebuild.size === 0) {
        console.log('No billing period changes for transaction');
        return null;
    }
    const { transactionId } = context.params;
    // Queue rebuilds for each affected period
    for (const period of Array.from(periodsToRebuild)) {
        await new Promise((resolve) => setTimeout(resolve, 100));
        try {
            // Idempotency: the rebuild function will skip if already up-to-date
            await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, uid, period);
            console.log(`Rebuilt ledger for ${uid}/${period} due to transaction ${transactionId}`);
        }
        catch (error) {
            console.error(`Failed to rebuild ledger for ${uid}/${period}:`, error);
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
    const now = new Date();
    const currentPeriod = (0, ledger_rollup_1.formatPeriod)(now);
    try {
        // Idempotency: the rebuild function will skip if already up-to-date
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
 * Callable function to rollback a monthly ledger to a previous version.
 */
exports.rollbackLedger = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to rollback ledgers');
    }
    const { uid } = context.auth;
    const { period, targetVersion } = data;
    if (!period || typeof period !== 'string') {
        throw new functions.https.HttpsError('invalid-argument', 'Must provide a valid period string (YYYY-MM)');
    }
    if (targetVersion === undefined || typeof targetVersion !== 'number') {
        throw new functions.https.HttpsError('invalid-argument', 'Must provide a target version number');
    }
    try {
        const previousLedger = await (0, ledger_rollup_1.rollbackMonthlyLedger)(db, uid, period, targetVersion);
        return {
            success: true,
            period,
            previousLedger,
            versionRolledBackTo: targetVersion,
        };
    }
    catch (error) {
        console.error(`Manual rollback failed for ${uid}/${period}:`, error);
        throw new functions.https.HttpsError('internal', `Failed to rollback ledger: ${error}`);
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
    calculatePendingDues: ledger_rollup_1.calculatePendingDues,
    fcmRentReminders: fcm_notifications_1.fcmRentReminders,
    fcmCleanupTokens: fcm_notifications_1.fcmCleanupTokens,
    sendFcmRentReminder: fcm_notifications_1.sendFcmRentReminder,
    removeAllFcmTokens: fcm_notifications_1.removeAllFcmTokens,
    recordSecurityDepositRefund: security_deposit_1.recordSecurityDepositRefund,
    rollbackMonthlyLedger: ledger_rollup_1.rollbackMonthlyLedger,
    rollbackLedger: exports.rollbackLedger,
};
//# sourceMappingURL=index.js.map