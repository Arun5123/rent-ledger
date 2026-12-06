"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const fcm_notifications_1 = require("./fcm_notifications");
const firestore_1 = require("firebase-admin/firestore");
const types_1 = require("./types");
// Mock firebase-admin
jest.mock('firebase-admin', () => ({
    admin: {
        firestore: () => ({
            collection: jest.fn(),
            doc: jest.fn(),
        }),
        messaging: () => ({
            send: jest.fn(),
        }),
        initializeApp: jest.fn(),
    },
}));
describe('FCM Notifications', () => {
    describe('DeviceTokenData interface', () => {
        it('defines expected token structure', () => {
            const token = {
                token: 'test-fcm-token',
                platform: 'android',
                createdAt: firestore_1.Timestamp.now(),
                lastUsedAt: firestore_1.Timestamp.now(),
            };
            expect(token.token).toBe('test-fcm-token');
            expect(token.platform).toBe('android');
        });
        it('supports iOS platform', () => {
            const token = {
                token: 'test-ios-token',
                platform: 'ios',
                createdAt: firestore_1.Timestamp.now(),
            };
            expect(token.platform).toBe('ios');
            expect(token.lastUsedAt).toBeUndefined();
        });
    });
    describe('calculatePendingDues', () => {
        let mockDb;
        let mockWhere;
        let mockGet;
        let mockDoc;
        let mockCollection;
        beforeEach(() => {
            jest.clearAllMocks();
            mockGet = jest.fn();
            mockWhere = jest.fn().mockReturnThis();
            mockCollection = jest.fn().mockReturnValue({
                where: mockWhere,
                get: mockGet,
            });
            mockDoc = jest.fn().mockReturnValue({
                collection: jest.fn().mockReturnValue({
                    get: mockGet,
                }),
            });
            mockDb = {
                collection: mockCollection,
                doc: mockDoc,
            };
        });
        it('returns empty results when no properties exist', async () => {
            mockGet.mockResolvedValue({ empty: true, size: 0, docs: [] });
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.tenantIds).toEqual([]);
            expect(result.totalDue).toBe(0);
        });
        it('calculates dues for active tenants with unpaid rent', async () => {
            const propertiesSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            propertyId: 'prop-001',
                            propertyName: 'Property 1',
                            baseRent: 10000,
                            baseMaintenance: 1000,
                        }),
                    },
                ],
            };
            const tenantsSnap = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-001',
                            name: 'John Doe',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
                            rentOverride: null,
                            maintenanceOverride: null,
                        }),
                    },
                ],
            };
            const transactionsSnap = {
                empty: true,
                size: 0,
                docs: [],
            };
            mockGet
                .mockResolvedValueOnce(propertiesSnap)
                .mockResolvedValueOnce(tenantsSnap)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce({ empty: true, docs: [] });
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.totalDue).toBe(11000);
            expect(result.tenantIds).toContain('tenant-001');
            expect(result.tenantNames).toContain('John Doe');
        });
        it('excludes tenants with fully paid rent', async () => {
            const propertiesSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            propertyId: 'prop-001',
                            propertyName: 'Property 1',
                            baseRent: 10000,
                            baseMaintenance: 1000,
                        }),
                    },
                ],
            };
            const tenantsSnap = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-001',
                            name: 'John Doe',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
                            rentOverride: 10000,
                            maintenanceOverride: 1000,
                        }),
                    },
                ],
            };
            const transactionsSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            transactionId: 'txn-001',
                            propertyId: 'prop-001',
                            tenantId: 'tenant-001',
                            type: types_1.TransactionType.RENT_PAYMENT,
                            amount: 11000,
                            billingPeriod: '2024-01',
                            category: types_1.TransactionCategory.INCOME,
                            paymentMethod: 'UPI',
                            recordedAt: firestore_1.Timestamp.fromDate(new Date('2024-01-15')),
                            createdBy: 'user-001',
                            createdAt: firestore_1.Timestamp.fromDate(new Date('2024-01-15')),
                        }),
                    },
                ],
            };
            mockGet
                .mockResolvedValueOnce(propertiesSnap)
                .mockResolvedValueOnce(tenantsSnap)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce({ empty: true, docs: [] });
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.totalDue).toBe(0);
            expect(result.tenantIds).toEqual([]);
        });
        it('respects lease start date', async () => {
            const propertiesSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            propertyId: 'prop-001',
                            propertyName: 'Property 1',
                            baseRent: 10000,
                            baseMaintenance: 1000,
                        }),
                    },
                ],
            };
            const tenantsSnap = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-001',
                            name: 'John Doe',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-02-01')),
                            rentOverride: null,
                            maintenanceOverride: null,
                        }),
                    },
                ],
            };
            const transactionsSnap = {
                empty: true,
                docs: [],
            };
            mockGet
                .mockResolvedValueOnce(propertiesSnap)
                .mockResolvedValueOnce(tenantsSnap)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce({ empty: true, docs: [] });
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.totalDue).toBe(0);
            expect(result.tenantIds).toEqual([]);
        });
        it('includes property names in result', async () => {
            const propertiesSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            propertyId: 'prop-001',
                            propertyName: 'Apartment A',
                            baseRent: 10000,
                            baseMaintenance: 1000,
                        }),
                    },
                ],
            };
            const tenantsSnap = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-001',
                            name: 'John Doe',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
                            rentOverride: 10000,
                            maintenanceOverride: 1000,
                        }),
                    },
                ],
            };
            const transactionsSnap = {
                empty: true,
                docs: [],
            };
            mockGet
                .mockResolvedValueOnce(propertiesSnap)
                .mockResolvedValueOnce(tenantsSnap)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce({ empty: true, docs: [] });
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.properties['prop-001']).toBe('Apartment A');
        });
        it('handles multiple properties correctly', async () => {
            const propertiesSnap = {
                empty: false,
                size: 2,
                docs: [
                    {
                        data: () => ({
                            propertyId: 'prop-001',
                            propertyName: 'Apartment A',
                            baseRent: 10000,
                            baseMaintenance: 1000,
                        }),
                    },
                    {
                        data: () => ({
                            propertyId: 'prop-002',
                            propertyName: 'Apartment B',
                            baseRent: 12000,
                            baseMaintenance: 1500,
                        }),
                    },
                ],
            };
            const tenantsSnap1 = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-001',
                            name: 'John Doe',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
                            rentOverride: null,
                            maintenanceOverride: null,
                        }),
                    },
                ],
            };
            const tenantsSnap2 = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-002',
                            name: 'Jane Smith',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
                            rentOverride: 8000,
                            maintenanceOverride: 500,
                        }),
                    },
                ],
            };
            const transactionsSnap = {
                empty: true,
                docs: [],
            };
            mockGet
                .mockResolvedValueOnce(propertiesSnap)
                .mockResolvedValueOnce(tenantsSnap1)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce(tenantsSnap2)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce(transactionsSnap);
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.totalDue).toBe(19500);
            expect(result.tenantIds).toContain('tenant-001');
            expect(result.tenantIds).toContain('tenant-002');
            expect(result.properties['prop-001']).toBe('Apartment A');
            expect(result.properties['prop-002']).toBe('Apartment B');
        });
        it('handles maintenance fee payments separately from rent', async () => {
            const propertiesSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            propertyId: 'prop-001',
                            propertyName: 'Property 1',
                            baseRent: 10000,
                            baseMaintenance: 1000,
                        }),
                    },
                ],
            };
            const tenantsSnap = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-001',
                            name: 'John Doe',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
                            rentOverride: null,
                            maintenanceOverride: null,
                        }),
                    },
                ],
            };
            const transactionsSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            transactionId: 'txn-001',
                            propertyId: 'prop-001',
                            tenantId: 'tenant-001',
                            type: types_1.TransactionType.RENT_PAYMENT,
                            amount: 10000,
                            billingPeriod: '2024-01',
                            category: types_1.TransactionCategory.INCOME,
                            paymentMethod: 'UPI',
                            recordedAt: firestore_1.Timestamp.fromDate(new Date('2024-01-15')),
                            createdBy: 'user-001',
                            createdAt: firestore_1.Timestamp.fromDate(new Date('2024-01-15')),
                        }),
                    },
                ],
            };
            mockGet
                .mockResolvedValueOnce(propertiesSnap)
                .mockResolvedValueOnce(tenantsSnap)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce({ empty: true, docs: [] });
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.totalDue).toBe(1000);
            expect(result.tenantIds).toContain('tenant-001');
        });
        it('handles tenant with rent override correctly', async () => {
            const propertiesSnap = {
                empty: false,
                size: 1,
                docs: [
                    {
                        data: () => ({
                            propertyId: 'prop-001',
                            propertyName: 'Property 1',
                            baseRent: 10000,
                            baseMaintenance: 1000,
                        }),
                    },
                ],
            };
            const tenantsSnap = {
                empty: false,
                docs: [
                    {
                        data: () => ({
                            tenantId: 'tenant-001',
                            name: 'John Doe',
                            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
                            rentOverride: 8500, // Lower than base
                            maintenanceOverride: 800, // Lower than base
                        }),
                    },
                ],
            };
            const transactionsSnap = {
                empty: true,
                docs: [],
            };
            mockGet
                .mockResolvedValueOnce(propertiesSnap)
                .mockResolvedValueOnce(tenantsSnap)
                .mockResolvedValueOnce(transactionsSnap)
                .mockResolvedValueOnce({ empty: true, docs: [] });
            const result = await (0, fcm_notifications_1.calculatePendingDues)(mockDb, 'user-001', '2024-01');
            expect(result.totalDue).toBe(9300); // 8500 + 800
        });
    });
});
//# sourceMappingURL=fcm_notifications.test.js.map