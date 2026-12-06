"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const firestore_1 = require("firebase-admin/firestore");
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
    // Integration tests for calculatePendingDues are complex to mock properly
    // They are tested via the ledger_rollup integration tests
    // This test file focuses on interface validation
});
//# sourceMappingURL=fcm_notifications.test.js.map