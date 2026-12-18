import { Firestore, Timestamp } from 'firebase-admin/firestore';
import * as functions from 'firebase-functions';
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
    platform: 'android' | 'ios';
    createdAt: Timestamp;
    lastUsedAt?: Timestamp;
}
export declare const SUPPORTED_RENT_REMINDER_DAYS: readonly [1, 5, 10, 15, 30];
export declare const RENT_REMINDER_SCHEDULE: string;
export declare const RENT_REMINDER_TIME_ZONE = "Asia/Kolkata";
export declare function isSupportedRentReminderDay(value: unknown): value is (typeof SUPPORTED_RENT_REMINDER_DAYS)[number];
export declare function getRentReminderDate(date?: Date): {
    day: number;
    period: string;
};
/**
 * Result of sending FCM to multiple devices.
 */
export interface FcmSendResult {
    success: boolean;
    messageId?: string;
    error?: string;
}
export declare function buildRentReminderMessage(tenantId: string, tenantName: string, period: string, totalDue: number, amount?: number, propertyId?: string): FcmMessage;
/**
 * Sends an FCM message to a single device token.
 * Updates the lastUsedAt timestamp on success.
 */
export declare function sendFcmToToken(db: Firestore, uid: string, token: string, message: FcmMessage): Promise<boolean>;
/**
 * Sends multiple FCM messages in batches with error handling.
 */
export declare function sendFcmBatch(db: Firestore, uid: string, tokens: string[], message: FcmMessage): Promise<{
    sent: number;
    failed: number;
    errors: string[];
}>;
/**
 * Calculates pending rent dues for all active tenants.
 * Similar to the Dart-side calculation but simplified for Cloud Functions.
 */
export declare function calculatePendingDues(db: Firestore, uid: string, period: string): Promise<{
    tenantIds: string[];
    tenantNames: string[];
    totalDue: number;
    properties: Record<string, string>;
}>;
/**
 * Handles scheduled rent reminder runs.
 * Finds all users with properties and sends reminders based on their preference.
 */
export declare function handleRentReminders(): Promise<{
    period: string;
    usersProcessed: number;
    notificationsSent: number;
}>;
/**
 * Scheduled function to send rent reminder notifications.
 * Runs on the 1st, 5th, 10th, 15th, or 30th of each month based on user preference.
 */
export declare const fcmRentReminders: functions.CloudFunction<unknown>;
/**
 * Scheduled function to clean up expired device tokens.
 * Runs daily at 03:00 AM IST.
 */
export declare const fcmCleanupTokens: functions.CloudFunction<unknown>;
/**
 * Callable function to send an immediate FCM rent reminder notification.
 */
export declare const sendFcmRentReminder: functions.HttpsFunction & functions.Runnable<any>;
/**
 * Removes all device tokens for a specific user.
 * Callable function that can be invoked when user disables notifications
 * or during account deletion.
 */
export declare const removeAllFcmTokens: functions.HttpsFunction & functions.Runnable<any>;
export declare const testExports: {
    sendFcmToToken: typeof sendFcmToToken;
    sendFcmBatch: typeof sendFcmBatch;
    calculatePendingDues: typeof calculatePendingDues;
    buildRentReminderMessage: typeof buildRentReminderMessage;
    removeAllFcmTokens: functions.HttpsFunction & functions.Runnable<any>;
};
