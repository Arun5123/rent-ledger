import { Firestore, Timestamp } from "firebase-admin/firestore";
import * as admin from "firebase-admin";
import * as functions from "firebase-functions";
import { fsPaths, TransactionType, TransactionCategory } from "./types";

/**
 * FCM message payload for rent reminders.
 */
export type FcmMessageData = {
  click_action: string;
  rental_period: string;
  tenant_count: string;
  total_due: string;
  tenant_id?: string;
  property_id?: string;
  amount?: string;
  period?: string;
};

export interface FcmMessage {
  notification: {
    title: string;
    body: string;
  };
  data: FcmMessageData;
}

/**
 * Device token document structure.
 */
export interface DeviceTokenData {
  token: string;
  platform: "android" | "ios";
  createdAt: Timestamp;
  lastUsedAt?: Timestamp;
}

/**
 * Configuration constants for FCM notifications.
 */
const FCM_CONFIG = {
  ANDROID: {
    priority: "high" as const,
    notification: {
      icon: "ic_launcher",
      color: "#1B4D3E",
    },
  },
  APNS: {
    headers: {
      "apns-priority": "10",
    },
    payload: {
      aps: {
        sound: "default",
        badge: 1,
        category: "RENT_REMINDER",
      },
    },
  },
  RETRY_ATTEMPTS: 3,
  BATCH_SIZE: 500,
} as const;

/**
 * Result of sending FCM to multiple devices.
 */
export interface FcmSendResult {
  success: boolean;
  messageId?: string;
  error?: string;
}

/**
 * Sends an FCM message to a single device token.
 * Updates the lastUsedAt timestamp on success.
 */
export async function sendFcmToToken(
  db: Firestore,
  uid: string,
  token: string,
  message: FcmMessage,
): Promise<boolean> {
  try {
    const response = await admin.messaging().send({
      token: token,
      notification: message.notification,
      data: message.data,
      android: FCM_CONFIG.ANDROID,
      apns: FCM_CONFIG.APNS,
    });

    // Update last used timestamp
    const devicesSnap = await db
      .collection(`users/${uid}/devices`)
      .where("token", "==", token)
      .limit(1)
      .get();

    if (!devicesSnap.empty) {
      await devicesSnap.docs[0].ref.update({ lastUsedAt: Timestamp.now() });
    }

    console.log(`FCM message sent successfully to ${uid}: ${response}`);
    return true;
  } catch (error) {
    console.error(
      `Failed to send FCM message to token for user ${uid}:`,
      error,
    );
    return false;
  }
}

/**
 * Sends multiple FCM messages in batches with error handling.
 */
export async function sendFcmBatch(
  db: Firestore,
  uid: string,
  tokens: string[],
  message: FcmMessage,
): Promise<{ sent: number; failed: number; errors: string[] }> {
  const errors: string[] = [];
  let sent = 0;
  let failed = 0;

  for (const token of tokens) {
    try {
      const result = await admin.messaging().send({
        token,
        notification: message.notification,
        data: message.data,
        android: FCM_CONFIG.ANDROID,
        apns: FCM_CONFIG.APNS,
      });

      // Update last used timestamp
      const deviceSnap = await db
        .collection(`users/${uid}/devices`)
        .where("token", "==", token)
        .limit(1)
        .get();

      if (!deviceSnap.empty) {
        await deviceSnap.docs[0].ref.update({ lastUsedAt: Timestamp.now() });
      }

      sent++;
    } catch (error: any) {
      failed++;
      errors.push(`${token}: ${error.message || String(error)}`);
    }
  }

  return { sent, failed, errors };
}

/**
 * Calculates pending rent dues for all active tenants.
 * Similar to the Dart-side calculation but simplified for Cloud Functions.
 */
export async function calculatePendingDues(
  db: Firestore,
  uid: string,
  period: string,
): Promise<{
  tenantIds: string[];
  tenantNames: string[];
  totalDue: number;
  properties: Record<string, string>;
}> {
  const propertiesSnap = await db
    .collection(fsPaths.properties(uid))
    .where("isArchived", "==", false)
    .get();

  const properties: Record<string, string> = {};
  for (const doc of propertiesSnap.docs) {
    const data = doc.data() as { propertyId: string; propertyName: string };
    properties[data.propertyId] = data.propertyName;
  }

  const tenantIds: string[] = [];
  const tenantNames: string[] = [];
  let totalDue = 0;

  for (const propId of Object.keys(properties)) {
    const tenantsSnap = await db
      .collection(`users/${uid}/properties/${propId}/tenants`)
      .where("status", "==", "ACTIVE")
      .get();

    for (const tenantDoc of tenantsSnap.docs) {
      const tenant = tenantDoc.data() as {
        tenantId: string;
        name: string;
        leaseStartDate: Timestamp;
        rentOverride?: number;
        maintenanceOverride?: number;
      };

      // Check if tenant has an active lease
      const leaseStart = tenant.leaseStartDate.toDate();
      const [year, month] = period.split("-").map((p) => parseInt(p, 10));
      const periodEnd = new Date(year, month, 0);

      if (leaseStart > periodEnd) continue;

      // Calculate expected rent
      const property = propertiesSnap.docs.find(
        (d) => d.data().propertyId === propId,
      );
      if (!property) continue;

      const propData = property.data() as {
        baseRent: number;
        baseMaintenance: number;
      };
      const monthlyRent =
        (tenant.rentOverride ?? propData.baseRent) +
        (tenant.maintenanceOverride ?? propData.baseMaintenance);

      // Check what's been collected this period
      const txnSnap = await db
        .collection(fsPaths.transactions(uid, propId))
        .where("tenantId", "==", tenant.tenantId)
        .where("billingPeriod", "==", period)
        .where("type", "in", [
          TransactionType.RENT_PAYMENT,
          TransactionType.MAINTENANCE_FEE,
        ])
        .get();

      const collected = txnSnap.docs.reduce(
        (sum, doc) => sum + (doc.data() as { amount: number }).amount,
        0,
      );
      const due = Math.max(0, monthlyRent - collected);

      if (due > 0.5) {
        tenantIds.push(tenant.tenantId);
        tenantNames.push(tenant.name);
        totalDue += due;
      }
    }
  }

  return { tenantIds, tenantNames, totalDue, properties };
}

/**
 * Handler for scheduled rent reminders.
 */
async function handleRentReminders(): Promise<{
  summary: {
    period: string;
    reminderDay: number;
    notificationsSent: number;
  };
}> {
  const db = admin.firestore();
  const now = new Date();
  const period = `${now.getFullYear()}-${(now.getMonth() + 1).toString().padStart(2, "0")}`;
  const reminderDay = now.getDate();

  console.log(
    `Sending rent reminders for day ${reminderDay}, period ${period}`,
  );

  // Find all users who have enabled notifications with this reminder day
  const usersSnap = await db.collection("users").get();
  let totalNotifications = 0;

  for (const userDoc of usersSnap.docs) {
    const uid = userDoc.id;
    const userData = userDoc.data() as { notificationsEnabled?: boolean };

    if (!userData.notificationsEnabled) continue;

    try {
      const dues = await calculatePendingDues(db, uid, period);

      if (dues.tenantIds.length === 0) {
        console.log(`No pending dues for user ${uid}`);
        continue;
      }

      // Get user's notification preferences for this day
      const profileSnap = await db.collection("users").doc(uid).get();
      const profile = profileSnap.data() as { rentReminderDay?: number };

      if (profile?.rentReminderDay !== reminderDay) continue;

      // Get device tokens
      const devicesSnap = await db.collection(`users/${uid}/devices`).get();

      if (devicesSnap.empty) {
        console.log(`No device tokens for user ${uid}`);
        continue;
      }

      // Send notification to each device
      for (const deviceDoc of devicesSnap.docs) {
        const device = deviceDoc.data() as DeviceTokenData;
        const total = dues.tenantIds.length;
        const names = dues.tenantNames.slice(0, 2).join(", ");
        const more = total > 2 ? ` and ${total - 2} more` : "";

        const message: FcmMessage = {
          notification: {
            title: "Rent due reminder",
            body: `${total} pending due${total === 1 ? "" : "s"} totaling ₹${dues.totalDue.toFixed(0)}${more} (${names}${more}). Tap to review.`,
          },
          data: {
            click_action: "OPEN_DASHBOARD",
            rental_period: period,
            tenant_count: total.toString(),
            total_due: dues.totalDue.toFixed(2),
          },
        };

        const sent = await sendFcmToToken(db, uid, device.token, message);
        if (sent) totalNotifications++;
      }

      console.log(`Sent ${dues.tenantIds.length} notifications to user ${uid}`);
    } catch (error) {
      console.error(`Failed to send reminders for user ${uid}:`, error);
    }
  }

  console.log(
    `Rent reminder complete: ${totalNotifications} notifications sent`,
  );

  return {
    summary: {
      period,
      reminderDay,
      notificationsSent: totalNotifications,
    },
  };
}

/**
 * Scheduled function to send rent reminder notifications.
 * Runs on the 5th, 10th, 15th, or 30th of each month based on user preference.
 */
export const fcmRentReminders = functions.pubsub
  .schedule("0 6 * * 5,10,15,30")
  .timeZone("Asia/Kolkata")
  .onRun(async () => {
    return handleRentReminders();
  });

/**
 * Scheduled function to clean up expired device tokens.
 * Runs daily at 03:00 AM IST.
 */
export const fcmCleanupTokens = functions.pubsub
  .schedule("0 3 * * *")
  .timeZone("Asia/Kolkata")
  .onRun(async () => {
    const db = admin.firestore();
    console.log("Starting device token cleanup");

    const usersSnap = await db.collection("users").get();
    let totalCleaned = 0;

    for (const userDoc of usersSnap.docs) {
      const uid = userDoc.id;
      const devicesSnap = await db.collection(`users/${uid}/devices`).get();

      for (const deviceDoc of devicesSnap.docs) {
        const device = deviceDoc.data() as DeviceTokenData;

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
export const sendFcmRentReminder = functions.https.onCall(
  async (
    data: {
      tenantId?: string;
      propertyId?: string;
      amount?: number;
      period?: string;
    },
    context: functions.https.CallableContext,
  ) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "Must be authenticated to send notifications",
      );
    }

    const { uid } = context.auth;
    const { tenantId, propertyId, amount, period } = data;

    if (!tenantId || !amount || typeof amount !== "number") {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Must provide tenantId and amount",
      );
    }

    try {
      const db = admin.firestore();

      const tenantSnap = await db
        .doc(fsPaths.property(uid, propertyId ?? ""))
        .collection("tenants")
        .doc(tenantId)
        .get();

      if (!tenantSnap.exists) {
        throw new functions.https.HttpsError("not-found", "Tenant not found");
      }

      const tenant = tenantSnap.data() as { name: string };
      const tenantName = tenant.name;

      const userSnap = await db.collection("users").doc(uid).get();
      const userData = userSnap.data() as {
        notificationsEnabled: boolean;
        rentReminderDay: number;
      };

      if (!userData.notificationsEnabled) {
        return { success: false, reason: "Notifications disabled" };
      }

      const devicesSnap = await db.collection(`users/${uid}/devices`).get();

      if (devicesSnap.empty) {
        return { success: false, reason: "No devices registered" };
      }

      // Calculate total due from ledger for this period
      const ledgerSnap = await db
        .collection(fsPaths.monthlyLedgers(uid))
        .doc(period ?? "")
        .get();

      let totalDue = amount.toString();
      if (ledgerSnap.exists) {
        const ledger = ledgerSnap.data() as { pendingDues: number };
        totalDue = ledger.pendingDues.toFixed(2);
      }

      const message: FcmMessage = {
        notification: {
          title: "Rent due reminder",
          body: `Rent due for ${tenantName}: ₹${amount.toFixed(0)}. Tap to review payment options.`,
        },
        data: {
          click_action: "OPEN_TENANT_DETAILS",
          tenant_id: tenantId,
          property_id: propertyId ?? "",
          amount: amount.toFixed(2),
          period: period ?? "",
          rental_period: period ?? "",
          tenant_count: "1",
          total_due: totalDue,
        },
      };

      let sentCount = 0;
      for (const deviceDoc of devicesSnap.docs) {
        const device = deviceDoc.data() as DeviceTokenData;
        const sent = await sendFcmToToken(db, uid, device.token, message);
        if (sent) sentCount++;
      }

      return { success: true, notificationsSent: sentCount };
    } catch (error) {
      console.error(`Failed to send immediate reminder:`, error);
      throw new functions.https.HttpsError(
        "internal",
        `Failed to send notification: ${error instanceof Error ? error.message : String(error)}`,
      );
    }
  },
);

// Re-export for testing
export const testExports = {
  sendFcmToToken,
  sendFcmBatch,
  calculatePendingDues,
};
