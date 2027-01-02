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
exports.backfillAllTransactionDateRanges = exports.backfillTransactionDateRanges = void 0;
const admin = __importStar(require("firebase-admin"));
const firestore_1 = require("firebase-admin/firestore");
const functions = __importStar(require("firebase-functions"));
/**
 * Backfill function to populate periodStart and periodEnd for existing transactions.
 * These fields are needed for more precise financial reporting and partitioning.
 *
 * Callable function - can be invoked from client or console.
 */
exports.backfillTransactionDateRanges = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to run backfill');
    }
    const { uid } = context.auth;
    const db = admin.firestore();
    // Optionally limit to a specific user's data if provided
    const targetUid = data.targetUid || uid;
    console.log(`Starting backfill of date ranges for user: ${targetUid}`);
    // Use collectionGroup to find all transactions for this user
    const transactionsSnapshot = await db
        .collectionGroup('transactions')
        .where('ownerId', '==', targetUid)
        .get();
    console.log(`Found ${transactionsSnapshot.size} transactions for user ${targetUid}.`);
    let totalUpdated = 0;
    let totalSkipped = 0;
    let totalErrors = 0;
    // Process in batches to avoid overwhelming Firestore and memory
    const BATCH_SIZE = 500;
    let batch = db.batch();
    let batchCount = 0;
    for (const doc of transactionsSnapshot.docs) {
        try {
            const transactionData = doc.data();
            // Only update if billingPeriod exists and date ranges are missing
            if (transactionData.billingPeriod && (!transactionData.periodStart || !transactionData.periodEnd)) {
                const parts = transactionData.billingPeriod.split('-');
                if (parts.length === 2) {
                    const year = parseInt(parts[0], 10);
                    const month = parseInt(parts[1], 10);
                    if (!isNaN(year) && !isNaN(month) && month >= 1 && month <= 12) {
                        // First day of the month
                        const startDate = new Date(Date.UTC(year, month - 1, 1));
                        // Last day of the month
                        const endDate = new Date(Date.UTC(year, month, 0, 23, 59, 59, 999));
                        batch.update(doc.ref, {
                            periodStart: firestore_1.Timestamp.fromDate(startDate),
                            periodEnd: firestore_1.Timestamp.fromDate(endDate),
                        });
                        batchCount++;
                        totalUpdated++;
                        // Commit batch when it reaches the limit
                        if (batchCount >= BATCH_SIZE) {
                            await batch.commit();
                            console.log(`Committed batch of ${batchCount} updates. Total updated: ${totalUpdated}`);
                            batch = db.batch();
                            batchCount = 0;
                        }
                    }
                    else {
                        totalSkipped++;
                    }
                }
                else {
                    totalSkipped++;
                }
            }
            else {
                totalSkipped++;
            }
        }
        catch (error) {
            console.error(`Error processing document ${doc.id}:`, error);
            totalErrors++;
        }
    }
    // Commit any remaining updates in the last batch
    if (batchCount > 0) {
        await batch.commit();
        console.log(`Committed final batch of ${batchCount} updates.`);
    }
    console.log('--- Backfill Summary ---');
    console.log(`Total transactions processed: ${transactionsSnapshot.size}`);
    console.log(`Total updated: ${totalUpdated}`);
    console.log(`Total skipped (already have dates or invalid): ${totalSkipped}`);
    console.log(`Total errors: ${totalErrors}`);
    return {
        success: true,
        totalProcessed: transactionsSnapshot.size,
        totalUpdated,
        totalSkipped,
        totalErrors,
    };
});
/**
 * Backfill ALL transactions across ALL users (admin only).
 * Use with caution - this will process all transactions in the database.
 */
exports.backfillAllTransactionDateRanges = functions.https.onCall(async (data, context) => {
    // Only allow admin users to run this
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to run backfill');
    }
    // Check for admin claim
    const adminClaim = context.auth.token.admin === true;
    if (!adminClaim) {
        throw new functions.https.HttpsError('permission-denied', 'Must be admin to run global backfill');
    }
    const db = admin.firestore();
    console.log('Starting GLOBAL backfill of date ranges for ALL users...');
    // Use collectionGroup to find ALL transactions
    const transactionsSnapshot = await db.collectionGroup('transactions').get();
    console.log(`Found ${transactionsSnapshot.size} transactions total across all users.`);
    let totalUpdated = 0;
    let totalSkipped = 0;
    let totalErrors = 0;
    // Process in batches
    const BATCH_SIZE = 500;
    let batch = db.batch();
    let batchCount = 0;
    for (const doc of transactionsSnapshot.docs) {
        try {
            const transactionData = doc.data();
            if (transactionData.billingPeriod && (!transactionData.periodStart || !transactionData.periodEnd)) {
                const parts = transactionData.billingPeriod.split('-');
                if (parts.length === 2) {
                    const year = parseInt(parts[0], 10);
                    const month = parseInt(parts[1], 10);
                    if (!isNaN(year) && !isNaN(month) && month >= 1 && month <= 12) {
                        const startDate = new Date(Date.UTC(year, month - 1, 1));
                        const endDate = new Date(Date.UTC(year, month, 0, 23, 59, 59, 999));
                        batch.update(doc.ref, {
                            periodStart: firestore_1.Timestamp.fromDate(startDate),
                            periodEnd: firestore_1.Timestamp.fromDate(endDate),
                        });
                        batchCount++;
                        totalUpdated++;
                        if (batchCount >= BATCH_SIZE) {
                            await batch.commit();
                            console.log(`Committed batch of ${batchCount} updates. Total updated: ${totalUpdated}`);
                            batch = db.batch();
                            batchCount = 0;
                        }
                    }
                    else {
                        totalSkipped++;
                    }
                }
                else {
                    totalSkipped++;
                }
            }
            else {
                totalSkipped++;
            }
        }
        catch (error) {
            console.error(`Error processing document ${doc.id}:`, error);
            totalErrors++;
        }
    }
    if (batchCount > 0) {
        await batch.commit();
        console.log(`Committed final batch of ${batchCount} updates.`);
    }
    console.log('--- Global Backfill Summary ---');
    console.log(`Total transactions processed: ${transactionsSnapshot.size}`);
    console.log(`Total updated: ${totalUpdated}`);
    console.log(`Total skipped (already have dates or invalid): ${totalSkipped}`);
    console.log(`Total errors: ${totalErrors}`);
    return {
        success: true,
        totalProcessed: transactionsSnapshot.size,
        totalUpdated,
        totalSkipped,
        totalErrors,
    };
});
//# sourceMappingURL=backfill_date_ranges.js.map