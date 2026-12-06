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
exports.testExports = exports.rebuildLedgersBatch = exports.rebuildLedgerForPeriod = exports.onTenantChange = exports.onTransactionChange = exports.monthlyLedgerRollup = void 0;
const functions = __importStar(require("firebase-functions"));
const admin = __importStar(require("firebase-admin"));
const ledger_rollup_1 = require("./ledger_rollup");
const types_1 = require("./types");
const fcm_notifications_1 = require("./fcm_notifications");
admin.initializeApp();
const db = admin.firestore();
/**
 * Scheduled function to run on the 1st of every month at 02:00 UTC
 * to rebuild the previous month's ledger.
 *
 * This is the authoritative source for monthly financial reports.
 */
exports.monthlyLedgerRollup = functions.pubsub
    .schedule('0 2 1 * *')
    .timeZone('Asia/Kolkata')
    .onRun(async (context) => {
    const now = new Date();
    const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    const period = (0, ledger_rollup_1.formatPeriod)(lastMonth);
    console.log(`Starting monthly ledger rollup for period ${period}`);
    // Find all users who have data in Firestore
    const usersSnap = await db.collection('users').get();
    const results = [];
    for (const userDoc of usersSnap.docs) {
        const uid = userDoc.id;
        try {
            const ledger = await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, uid, period);
            results.push({ uid, period, success: true });
            console.log(`Rebuild successful for user ${uid}: ${ledger?.period}`);
        }
        catch (error) {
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
exports.onTransactionChange = functions.firestore
    .document('users/{uid}/properties/{propertyId}/transactions/{transactionId}')
    .onWrite(async (change, context) => {
    const { uid, propertyId, transactionId } = context.params;
    const before = change.before.data();
    const after = change.after.data();
    // Determine if this transaction affects which periods
    const periodsToRebuild = new Set();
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
    let ownerId = uid;
    if (after?.ownerId) {
        ownerId = after.ownerId;
    }
    else if (before?.ownerId) {
        ownerId = before.ownerId;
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
        await new Promise(resolve => setTimeout(resolve, 100));
        try {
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
    if (after.status !== 'ACTIVE') {
        return null;
    }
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
        console.error(`Failed to rebuild ledger:`, error);
    }
    return null;
});
/**
 * Manual callable function for admins to rebuild a specific period.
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
    const parts = period.split('-');
    if (parts.length !== 2) {
        throw new functions.https.HttpsError('invalid-argument', 'Period must be in YYYY-MM format');
    }
    const [yearStr, monthStr] = parts;
    const year = parseInt(yearStr, 10);
    const month = parseInt(monthStr, 10);
    if (isNaN(year) || isNaN(month) || month < 1 || month > 12) {
        throw new functions.https.HttpsError('invalid-argument', 'Invalid year or month in period');
    }
    try {
        const ledger = await (0, ledger_rollup_1.rebuildMonthlyLedger)(db, uid, period);
        return {
            success: true,
            period,
            ledger,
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
};
//# sourceMappingURL=index.backup.js.map