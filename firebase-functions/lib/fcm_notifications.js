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
exports.testExports = exports.removeAllFcmTokens = exports.sendFcmRentReminder = exports.fcmCleanupTokens = exports.fcmRentReminders = exports.RENT_REMINDER_TIME_ZONE = exports.RENT_REMINDER_SCHEDULE = exports.SUPPORTED_RENT_REMINDER_DAYS = void 0;
exports.isSupportedRentReminderDay = isSupportedRentReminderDay;
exports.getRentReminderDate = getRentReminderDate;
exports.buildRentReminderMessage = buildRentReminderMessage;
exports.sendFcmToToken = sendFcmToToken;
exports.sendFcmBatch = sendFcmBatch;
exports.calculatePendingDues = calculatePendingDues;
exports.handleRentReminders = handleRentReminders;
const firestore_1 = require("firebase-admin/firestore");
const admin = __importStar(require("firebase-admin"));
const functions = __importStar(require("firebase-functions"));
const types_1 = require("./types");
/**
 * Configuration constants for FCM notifications.
 */
const FCM_CONFIG = {
    ANDROID: {
        priority: 'high',
        notification: {
            icon: 'ic_launcher',
            color: '#1B4D3E',
        },
    },
    APNS: {
        headers: {
            'apns-priority': '10',
        },
        payload: {
            aps: {
                sound: 'default',
                badge: 1,
                category: 'RENT_REMINDER',
            },
        },
    },
    RETRY_ATTEMPTS: 3,
    BATCH_SIZE: 500,
};
exports.SUPPORTED_RENT_REMINDER_DAYS = [1, 5, 10, 15, 30];
exports.RENT_REMINDER_SCHEDULE = `0 6 ${exports.SUPPORTED_RENT_REMINDER_DAYS.join(',')} * *`;
exports.RENT_REMINDER_TIME_ZONE = 'Asia/Kolkata';
function isSupportedRentReminderDay(value) {
    return typeof value === 'number'
        && exports.SUPPORTED_RENT_REMINDER_DAYS.includes(value);
}
function getRentReminderDate(date = new Date()) {
    const parts = new Intl.DateTimeFormat('en-US', {
        timeZone: exports.RENT_REMINDER_TIME_ZONE,
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
    }).formatToParts(date);
    const values = Object.fromEntries(parts
        .filter((part) => part.type !== 'literal')
        .map((part) => [part.type, part.value]));
    return {
        day: Number(values.day),
        period: `${values.year}-${values.month}`,
    };
}
function buildRentReminderMessage(tenantId, tenantName, period, totalDue, amount, propertyId) {
    return {
        notification: {
            title: 'Rent due reminder',
            body: amount === undefined
                ? `Rent due for ${tenantName}. Tap to review payment options.`
                : `Rent due for ${tenantName}: ₹${amount.toFixed(0)}. Tap to review payment options.`,
        },
        data: {
            click_action: 'OPEN_TENANT_DETAILS',
            tenant_id: tenantId,
            property_id: propertyId ?? '',
            ...(amount === undefined ? {} : { amount: amount.toFixed(2) }),
            period,
            rental_period: period,
            tenant_count: '1',
            total_due: totalDue.toFixed(2),
        },
    };
}
/**
 * Sends an FCM message to a single device token.
 * Updates the lastUsedAt timestamp on success.
 */
async function sendFcmToToken(db, uid, token, message) {
    try {
        const response = await admin.messaging().send({
            token,
            notification: message.notification,
            data: message.data,
            android: FCM_CONFIG.ANDROID,
            apns: FCM_CONFIG.APNS,
        });
        // Update last used timestamp
        const devicesSnap = await db
            .collection(`users/${uid}/devices`)
            .where('token', '==', token)
            .limit(1)
            .get();
        if (!devicesSnap.empty) {
            await devicesSnap.docs[0].ref.update({ lastUsedAt: firestore_1.Timestamp.now() });
        }
        console.log(`FCM message sent successfully to ${uid}: ${response}`);
        return true;
    }
    catch (error) {
        console.error(`Failed to send FCM message to token for user ${uid}:`, error);
        return false;
    }
}
/**
 * Sends multiple FCM messages in batches with error handling.
 */
async function sendFcmBatch(db, uid, tokens, message) {
    const errors = [];
    let sent = 0;
    let failed = 0;
    for (const token of tokens) {
        try {
            const response = await admin.messaging().send({
                token,
                notification: message.notification,
                data: message.data,
                android: FCM_CONFIG.ANDROID,
                apns: FCM_CONFIG.APNS,
            });
            // Update last used timestamp
            const deviceSnap = await db
                .collection(`users/${uid}/devices`)
                .where('token', '==', token)
                .limit(1)
                .get();
            if (!deviceSnap.empty) {
                await deviceSnap.docs[0].ref.update({ lastUsedAt: firestore_1.Timestamp.now() });
            }
            sent++;
            console.log(`FCM sent: ${response}`);
        }
        catch (error) {
            failed++;
            errors.push(`${token}: ${error instanceof Error ? error.message : String(error)}`);
        }
    }
    return { sent, failed, errors };
}
/**
 * Calculates pending rent dues for all active tenants.
 * Similar to the Dart-side calculation but simplified for Cloud Functions.
 */
async function calculatePendingDues(db, uid, period) {
    const propertiesSnap = await db
        .collection(types_1.fsPaths.properties(uid))
        .where('isArchived', '==', false)
        .get();
    const properties = {};
    for (const doc of propertiesSnap.docs) {
        const data = doc.data();
        properties[data.propertyId] = data.propertyName;
    }
    const tenantIds = [];
    const tenantNames = [];
    let totalDue = 0;
    for (const propId of Object.keys(properties)) {
        const tenantsSnap = await db
            .collection(`users/${uid}/properties/${propId}/tenants`)
            .where('status', '==', 'ACTIVE')
            .get();
        for (const tenantDoc of tenantsSnap.docs) {
            const tenant = tenantDoc.data();
            // Check if tenant has an active lease
            const leaseStart = tenant.leaseStartDate.toDate();
            const [year, month] = period.split('-').map((p) => parseInt(p, 10));
            const periodEnd = new Date(year, month, 0);
            if (leaseStart > periodEnd)
                continue;
            // Calculate expected rent
            const propertySnap = await db
                .doc(types_1.fsPaths.property(uid, propId))
                .get();
            const property = propertySnap.data();
            if (!property)
                continue;
            const baseRent = tenant.rentOverride ?? property.baseRent;
            const baseMaintenance = tenant.maintenanceOverride ?? property.baseMaintenance;
            const expected = baseRent + baseMaintenance;
            // Query transactions for this tenant in this period
            const transactionsSnap = await db
                .collection(types_1.fsPaths.transactions(uid, propId))
                .where('tenantId', '==', tenant.tenantId)
                .where('billingPeriod', '==', period)
                .get();
            let collected = 0;
            transactionsSnap.forEach((doc) => {
                const txn = doc.data();
                if (txn.type === types_1.TransactionType.RENT_PAYMENT ||
                    txn.type === types_1.TransactionType.MAINTENANCE_FEE) {
                    collected += txn.amount;
                }
            });
            const pending = Math.max(0, expected - collected);
            if (pending > 0.5) {
                tenantIds.push(tenant.tenantId);
                tenantNames.push(tenant.name);
                totalDue += pending;
            }
        }
    }
    return { tenantIds, tenantNames, totalDue, properties };
}
/**
 * Sends rent reminders for a specific user.
 */
async function sendRemindersForUser(db, uid, period) {
    const pending = await calculatePendingDues(db, uid, period);
    if (pending.tenantIds.length === 0) {
        return { notificationsSent: 0 };
    }
    const devicesSnap = await db.collection(`users/${uid}/devices`).get();
    if (devicesSnap.empty) {
        return { notificationsSent: 0 };
    }
    let notificationsSent = 0;
    const tokens = devicesSnap.docs.map((d) => d.data().token);
    for (let i = 0; i < pending.tenantIds.length; i++) {
        const tenantId = pending.tenantIds[i];
        const tenantName = pending.tenantNames[i];
        const message = buildRentReminderMessage(tenantId, tenantName, period, pending.totalDue);
        message.data.tenant_count = pending.tenantIds.length.toString();
        for (const token of tokens) {
            const sent = await sendFcmToToken(db, uid, token, message);
            if (sent)
                notificationsSent++;
        }
    }
    return { notificationsSent };
}
/**
 * Handles scheduled rent reminder runs.
 * Finds all users with properties and sends reminders based on their preference.
 */
async function handleRentReminders() {
    const db = admin.firestore();
    const { day: reminderDay, period } = getRentReminderDate();
    console.log(`[FCM] Running rent reminders for day ${reminderDay}, period ${period}`);
    // Find all users who have active properties
    const propertiesSnap = await db
        .collectionGroup('properties')
        .where('isArchived', '==', false)
        .select('ownerId')
        .get();
    const userIds = new Set();
    propertiesSnap.forEach((doc) => {
        const data = doc.data();
        if (data.ownerId)
            userIds.add(data.ownerId);
    });
    let totalNotifications = 0;
    for (const uid of userIds) {
        const userSnap = await db.collection('users').doc(uid).get();
        const userData = userSnap.data();
        if (!userData?.notificationsEnabled)
            continue;
        if (isSupportedRentReminderDay(userData?.rentReminderDay)
            && reminderDay === userData.rentReminderDay) {
            console.log(`[FCM] Sending rent reminders for user ${uid}`);
            const result = await sendRemindersForUser(db, uid, period);
            totalNotifications += result.notificationsSent;
        }
    }
    return {
        period,
        usersProcessed: userIds.size,
        notificationsSent: totalNotifications,
    };
}
/**
 * Scheduled function to send rent reminder notifications.
 * Runs on the 1st, 5th, 10th, 15th, or 30th of each month based on user preference.
 */
exports.fcmRentReminders = functions.pubsub
    .schedule(exports.RENT_REMINDER_SCHEDULE)
    .timeZone(exports.RENT_REMINDER_TIME_ZONE)
    .onRun(async () => {
    return handleRentReminders();
});
/**
 * Scheduled function to clean up expired device tokens.
 * Runs daily at 03:00 AM IST.
 */
exports.fcmCleanupTokens = functions.pubsub
    .schedule('0 3 * * *')
    .timeZone('Asia/Kolkata')
    .onRun(async () => {
    const db = admin.firestore();
    console.log('Starting device token cleanup');
    const usersSnap = await db.collection('users').get();
    let totalCleaned = 0;
    for (const userDoc of usersSnap.docs) {
        const uid = userDoc.id;
        const devicesSnap = await db.collection(`users/${uid}/devices`).get();
        for (const deviceDoc of devicesSnap.docs) {
            const device = deviceDoc.data();
            if (device.lastUsedAt) {
                const lastUsed = device.lastUsedAt.toDate();
                const thirtyDaysAgo = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000);
                if (lastUsed < thirtyDaysAgo) {
                    await db
                        .collection(`users/${uid}/devices`)
                        .doc(deviceDoc.id)
                        .delete();
                    totalCleaned++;
                    console.log(`Removed expired token for user ${uid}`);
                }
            }
        }
    }
    console.log(`Cleanup complete: ${totalCleaned} tokens removed`);
    return { summary: { tokensRemoved: totalCleaned } };
});
/**
 * Callable function to send an immediate FCM rent reminder notification.
 */
exports.sendFcmRentReminder = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to send notifications');
    }
    const { uid } = context.auth;
    const { tenantId, propertyId, amount, period } = data;
    if (typeof tenantId !== 'string' ||
        tenantId.trim().length === 0 ||
        typeof propertyId !== 'string' ||
        propertyId.trim().length === 0 ||
        typeof amount !== 'number' ||
        !Number.isFinite(amount) ||
        amount <= 0) {
        throw new functions.https.HttpsError('invalid-argument', 'Must provide tenantId, propertyId, and a positive amount');
    }
    if (period !== undefined && !/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
        throw new functions.https.HttpsError('invalid-argument', 'Period must be in YYYY-MM format');
    }
    try {
        const db = admin.firestore();
        const tenantSnap = await db
            .doc(types_1.fsPaths.property(uid, propertyId ?? ''))
            .collection('tenants')
            .doc(tenantId)
            .get();
        if (!tenantSnap.exists) {
            throw new functions.https.HttpsError('not-found', 'Tenant not found');
        }
        const tenant = tenantSnap.data();
        const tenantName = tenant.name;
        const userSnap = await db.collection('users').doc(uid).get();
        const userData = userSnap.data();
        if (!userData.notificationsEnabled) {
            return { success: false, reason: 'Notifications disabled' };
        }
        const devicesSnap = await db.collection(`users/${uid}/devices`).get();
        if (devicesSnap.empty) {
            return { success: false, reason: 'No devices registered' };
        }
        // Calculate total due from ledger for this period
        const ledgerSnap = await db
            .collection(types_1.fsPaths.monthlyLedgers(uid))
            .doc(period ?? '')
            .get();
        let totalDue = amount.toString();
        if (ledgerSnap.exists) {
            const ledger = ledgerSnap.data();
            totalDue = ledger.pendingDues.toFixed(2);
        }
        const message = buildRentReminderMessage(tenantId, tenantName, period ?? '', Number(totalDue), amount, propertyId);
        let sentCount = 0;
        for (const deviceDoc of devicesSnap.docs) {
            const device = deviceDoc.data();
            const sent = await sendFcmToToken(db, uid, device.token, message);
            if (sent)
                sentCount++;
        }
        return { success: true, notificationsSent: sentCount };
    }
    catch (error) {
        if (error instanceof functions.https.HttpsError)
            throw error;
        console.error('Failed to send immediate reminder:', error);
        throw new functions.https.HttpsError('internal', `Failed to send notification: ${error instanceof Error ? error.message : String(error)}`);
    }
});
/**
 * Removes all device tokens for a specific user.
 * Callable function that can be invoked when user disables notifications
 * or during account deletion.
 */
exports.removeAllFcmTokens = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to remove FCM tokens');
    }
    const { uid } = context.auth;
    const { dryRun = false } = data;
    try {
        const db = admin.firestore();
        const devicesSnap = await db.collection(`users/${uid}/devices`).get();
        const tokenCount = devicesSnap.size;
        let deletedCount = 0;
        if (!dryRun) {
            const batch = db.batch();
            devicesSnap.docs.forEach((doc) => {
                batch.delete(doc.ref);
            });
            if (devicesSnap.docs.length > 0) {
                await batch.commit();
            }
            deletedCount = tokenCount;
        }
        console.log(`Removed ${deletedCount} FCM tokens for user ${uid}`);
        return {
            success: true,
            tokensRemoved: deletedCount,
            previousTokenCount: tokenCount,
        };
    }
    catch (error) {
        console.error(`Failed to remove FCM tokens for user ${uid}:`, error);
        throw new functions.https.HttpsError('internal', `Failed to remove FCM tokens: ${error instanceof Error ? error.message : String(error)}`);
    }
});
// Re-export for testing
exports.testExports = {
    sendFcmToToken,
    sendFcmBatch,
    calculatePendingDues,
    buildRentReminderMessage,
    removeAllFcmTokens: exports.removeAllFcmTokens,
};
//# sourceMappingURL=fcm_notifications.js.map