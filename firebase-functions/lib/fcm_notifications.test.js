"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const firestore_1 = require("firebase-admin/firestore");
const fcm_notifications_1 = require("./fcm_notifications");
describe('FCM Notifications', () => {
    describe('DeviceTokenData interface', () => {
        it('defines expected token structure', () => {
            const token = {
                token: 'test-token-123',
                platform: 'android',
                createdAt: firestore_1.Timestamp.now(),
            };
            expect(token.token).toBe('test-token-123');
            expect(token.platform).toBe('android');
            expect(token.createdAt).toBeDefined();
        });
        it('supports iOS platform', () => {
            const token = {
                token: 'ios-token-456',
                platform: 'ios',
                createdAt: firestore_1.Timestamp.now(),
            };
            expect(token.platform).toBe('ios');
        });
    });
    describe('rent reminder payloads', () => {
        it('contains only string data values required by FCM', () => {
            const message = (0, fcm_notifications_1.buildRentReminderMessage)('tenant-1', 'Suresh', '2026-12', 18500, 15000, 'property-1');
            expect(message.notification.title).toBe('Rent due reminder');
            expect(message.notification.body).toContain('Suresh');
            expect(message.data).toEqual(expect.objectContaining({
                tenant_id: 'tenant-1',
                property_id: 'property-1',
                amount: '15000.00',
                rental_period: '2026-12',
                total_due: '18500.00',
            }));
            expect(Object.values(message.data).every((value) => typeof value === 'string')).toBe(true);
        });
    });
    describe('rent reminder scheduler', () => {
        it('runs at 06:00 IST on every supported reminder day', () => {
            expect(fcm_notifications_1.RENT_REMINDER_SCHEDULE).toBe('0 6 1,5,10,15,30 * *');
            expect(fcm_notifications_1.RENT_REMINDER_TIME_ZONE).toBe('Asia/Kolkata');
        });
        it('accepts only days represented by the scheduler', () => {
            expect(fcm_notifications_1.SUPPORTED_RENT_REMINDER_DAYS).toEqual([1, 5, 10, 15, 30]);
            expect(fcm_notifications_1.SUPPORTED_RENT_REMINDER_DAYS.every(fcm_notifications_1.isSupportedRentReminderDay)).toBe(true);
            expect((0, fcm_notifications_1.isSupportedRentReminderDay)(0)).toBe(false);
            expect((0, fcm_notifications_1.isSupportedRentReminderDay)(28)).toBe(false);
            expect((0, fcm_notifications_1.isSupportedRentReminderDay)(31)).toBe(false);
            expect((0, fcm_notifications_1.isSupportedRentReminderDay)('5')).toBe(false);
        });
        it('uses the India date when deriving the reminder period', () => {
            const result = (0, fcm_notifications_1.getRentReminderDate)(new Date('2026-01-31T23:00:00.000Z'));
            expect(result).toEqual({ day: 1, period: '2026-02' });
        });
    });
    // Integration tests for removeAllFcmTokens are complex to mock properly
    // They require Firebase Auth context and Firestore mocking
    // This test file focuses on interface validation
    describe('removeAllFcmTokens import', () => {
        it('exports removeAllFcmTokens function', () => {
            expect(fcm_notifications_1.testExports.removeAllFcmTokens).toBeDefined();
            expect(typeof fcm_notifications_1.testExports.removeAllFcmTokens).toBe('function');
        });
    });
});
//# sourceMappingURL=fcm_notifications.test.js.map