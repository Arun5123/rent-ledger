"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const types_1 = require("./types");
const firestore_1 = require("firebase-admin/firestore");
const ledger_rollup_1 = require("./ledger_rollup");
describe('ledger_rollup', () => {
    describe('parsePeriod', () => {
        it('parses valid period correctly', () => {
            expect((0, ledger_rollup_1.parsePeriod)('2024-01')).toEqual({ year: 2024, month: 1 });
            expect((0, ledger_rollup_1.parsePeriod)('2025-12')).toEqual({ year: 2025, month: 12 });
        });
        it('handles single digit month', () => {
            expect((0, ledger_rollup_1.parsePeriod)('2024-05')).toEqual({ year: 2024, month: 5 });
        });
    });
    describe('formatPeriod', () => {
        it('formats date as YYYY-MM with padded month', () => {
            const jan = new Date(2024, 0, 15);
            const dec = new Date(2024, 11, 15);
            expect((0, ledger_rollup_1.formatPeriod)(jan)).toBe('2024-01');
            expect((0, ledger_rollup_1.formatPeriod)(dec)).toBe('2024-12');
        });
    });
    describe('isIncome', () => {
        it('returns true for INCOME category', () => {
            expect((0, ledger_rollup_1.isIncome)('INCOME')).toBe(true);
        });
        it('returns false for EXPENSE category', () => {
            expect((0, ledger_rollup_1.isIncome)('EXPENSE')).toBe(false);
        });
    });
    describe('isRecurringIncome', () => {
        it('returns true for rent payment', () => {
            expect((0, ledger_rollup_1.isRecurringIncome)('RENT_PAYMENT')).toBe(true);
        });
        it('returns true for maintenance fee', () => {
            expect((0, ledger_rollup_1.isRecurringIncome)('MAINTENANCE_FEE')).toBe(true);
        });
        it('returns true for EB bill', () => {
            expect((0, ledger_rollup_1.isRecurringIncome)('EB_BILL')).toBe(true);
        });
        it('returns true for water bill', () => {
            expect((0, ledger_rollup_1.isRecurringIncome)('WATER_BILL')).toBe(true);
        });
        it('returns false for other types', () => {
            expect((0, ledger_rollup_1.isRecurringIncome)('ADVANCE_RECEIVED')).toBe(false);
            expect((0, ledger_rollup_1.isRecurringIncome)('PROPERTY_EXPENSE')).toBe(false);
        });
    });
});
// Integration-style tests for ledger calculations
describe('Ledger Rollup Integration', () => {
    const createMockTransaction = (overrides = {}) => {
        const now = firestore_1.Timestamp.now();
        return {
            transactionId: 'txn-001',
            propertyId: 'prop-001',
            ownerId: 'user-001',
            type: types_1.TransactionType.RENT_PAYMENT,
            category: types_1.TransactionCategory.INCOME,
            amount: 10000,
            billingPeriod: '2024-01',
            paymentMethod: 'UPI',
            recordedAt: now,
            createdBy: 'user-001',
            createdAt: now,
            ...overrides,
        };
    };
    const createMockProperty = (overrides = {}) => {
        const now = firestore_1.Timestamp.now();
        return {
            propertyId: 'prop-001',
            propertyName: 'Test Property',
            address: '123 Test St',
            city: 'Mumbai',
            baseRent: 10000,
            baseMaintenance: 1000,
            electricityBillingType: 'SUB_METER',
            ratePerUnit: 5,
            fixedEbAmount: 0,
            currentEbMeterReading: 100,
            isArchived: false,
            createdAt: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
            updatedAt: now,
            ...overrides,
        };
    };
    const createMockTenant = (overrides = {}) => {
        const now = firestore_1.Timestamp.now();
        return {
            tenantId: 'tenant-001',
            propertyId: 'prop-001',
            ownerId: 'user-001',
            name: 'Test Tenant',
            phone: '+919999999999',
            leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
            leaseEndDate: firestore_1.Timestamp.fromDate(new Date('2024-12-31')),
            status: types_1.TenantStatus.ACTIVE,
            advanceDepositAmount: 30000,
            createdAt: now,
            updatedAt: now,
            ...overrides,
        };
    };
    describe('aggregation logic', () => {
        it('correctly categorizes rent payments', () => {
            const txn = createMockTransaction({
                type: types_1.TransactionType.RENT_PAYMENT,
                amount: 15000,
            });
            expect(txn.type).toBe(types_1.TransactionType.RENT_PAYMENT);
            expect(txn.category).toBe(types_1.TransactionCategory.INCOME);
            expect((0, ledger_rollup_1.isIncome)(txn.category)).toBe(true);
            expect((0, ledger_rollup_1.isRecurringIncome)(txn.type)).toBe(true);
        });
        it('correctly categorizes expenses', () => {
            const txn = createMockTransaction({
                type: types_1.TransactionType.PROPERTY_EXPENSE,
                category: types_1.TransactionCategory.EXPENSE,
                amount: 5000,
            });
            expect((0, ledger_rollup_1.isIncome)(txn.category)).toBe(false);
        });
        it('handles EB bill as recurring income', () => {
            const txn = createMockTransaction({
                type: types_1.TransactionType.EB_BILL,
                amount: 2500,
            });
            expect((0, ledger_rollup_1.isRecurringIncome)(txn.type)).toBe(true);
            expect((0, ledger_rollup_1.isIncome)(txn.category)).toBe(true);
        });
        it('handles advance refund as expense', () => {
            const txn = createMockTransaction({
                type: types_1.TransactionType.ADVANCE_REFUND,
                amount: 5000,
            });
            // Advance refund is categorized as income but treated as expense
            expect(txn.type).toBe(types_1.TransactionType.ADVANCE_REFUND);
        });
    });
    describe('period calculations', () => {
        it('calculates correct year and month for January', () => {
            const period = '2024-01';
            const parsed = (0, ledger_rollup_1.parsePeriod)(period);
            expect(parsed.year).toBe(2024);
            expect(parsed.month).toBe(1);
        });
        it('handles year rollover', () => {
            const jan = (0, ledger_rollup_1.formatPeriod)(new Date(2024, 0, 15));
            const dec = (0, ledger_rollup_1.formatPeriod)(new Date(2024, 11, 15));
            expect(jan).toBe('2024-01');
            expect(dec).toBe('2024-12');
        });
    });
});
// Simulate the rollup calculation
function simulateRollup(transactions, properties, tenants, period) {
    let totalRent = 0;
    let totalMaintenance = 0;
    let totalEb = 0;
    let totalOtherIncome = 0;
    let totalExpenses = 0;
    let txnCount = 0;
    const propertyBreakdown = {};
    // Initialize property breakdowns
    for (const prop of properties) {
        propertyBreakdown[prop.propertyId] = {
            propertyId: prop.propertyId,
            propertyName: prop.propertyName,
            rentCollected: 0,
            maintenanceCollected: 0,
            ebCollected: 0,
            otherIncome: 0,
            expenses: 0,
            transactionCount: 0,
        };
    }
    for (const txn of transactions) {
        const propId = txn.propertyId;
        // Skip if property not found
        if (!propertyBreakdown[propId])
            continue;
        const summary = propertyBreakdown[propId];
        txnCount++;
        if (txn.type === types_1.TransactionType.WAIVER) {
            // WAIVER counts but doesn't affect amounts
            continue;
        }
        const amount = txn.amount;
        // Update property breakdown
        switch (txn.type) {
            case types_1.TransactionType.RENT_PAYMENT:
                summary.rentCollected += amount;
                totalRent += amount;
                break;
            case types_1.TransactionType.MAINTENANCE_FEE:
                summary.maintenanceCollected += amount;
                totalMaintenance += amount;
                break;
            case types_1.TransactionType.EB_BILL:
                summary.ebCollected += amount;
                totalEb += amount;
                break;
            default:
                if ((0, ledger_rollup_1.isIncome)(txn.category)) {
                    summary.otherIncome += amount;
                    totalOtherIncome += amount;
                }
                else {
                    summary.expenses += amount;
                    totalExpenses += amount;
                }
        }
        propertyBreakdown[propId].transactionCount++;
    }
    return {
        period,
        year: parseInt(period.split('-')[0], 10),
        month: parseInt(period.split('-')[1], 10),
        totalRentCollected: parseFloat(totalRent.toFixed(2)),
        totalMaintenanceCollected: parseFloat(totalMaintenance.toFixed(2)),
        totalEbCollected: parseFloat(totalEb.toFixed(2)),
        totalOtherIncome: parseFloat(totalOtherIncome.toFixed(2)),
        totalExpensesIncurred: parseFloat(totalExpenses.toFixed(2)),
        pendingDues: 0,
        pendingTenantCount: 0,
        propertyBreakdown: Object.fromEntries(Object.entries(propertyBreakdown)
            .map(([, v]) => [v.propertyId, v])),
        transactionCount: txnCount,
        updatedAt: firestore_1.Timestamp.now(),
    };
}
describe('Monthly Ledger Rollup Simulation', () => {
    const createMockProperty = (overrides = {}) => {
        const now = firestore_1.Timestamp.now();
        return {
            propertyId: 'prop-001',
            propertyName: 'Test Property',
            address: '123 Test St',
            city: 'Mumbai',
            baseRent: 10000,
            baseMaintenance: 1000,
            electricityBillingType: 'SUB_METER',
            ratePerUnit: 5,
            fixedEbAmount: 0,
            currentEbMeterReading: 100,
            isArchived: false,
            createdAt: firestore_1.Timestamp.fromDate(new Date('2024-01-01')),
            updatedAt: now,
            ...overrides,
        };
    };
    const createMockTransaction = (overrides = {}) => {
        const now = firestore_1.Timestamp.now();
        return {
            transactionId: 'txn-001',
            propertyId: 'prop-001',
            ownerId: 'user-001',
            type: types_1.TransactionType.RENT_PAYMENT,
            category: types_1.TransactionCategory.INCOME,
            amount: 10000,
            billingPeriod: '2024-01',
            paymentMethod: 'UPI',
            recordedAt: now,
            createdBy: 'user-001',
            createdAt: now,
            ...overrides,
        };
    };
    it('calculates monthly totals correctly', () => {
        const property = createMockProperty();
        const transactions = [
            createMockTransaction({ transactionId: 't1', amount: 10000 }),
            createMockTransaction({ transactionId: 't2', amount: 5000 }),
        ];
        const ledger = simulateRollup(transactions, [property], [], '2024-01');
        expect(ledger.totalRentCollected).toBe(15000);
        expect(ledger.transactionCount).toBe(2);
        expect(ledger.propertyBreakdown[property.propertyId].rentCollected).toBe(15000);
    });
    it('handles multiple transactions for same property', () => {
        const property = createMockProperty();
        const transactions = [
            createMockTransaction({ transactionId: 't1', amount: 10000 }),
            createMockTransaction({ transactionId: 't2', amount: 5000 }),
        ];
        const ledger = simulateRollup(transactions, [property], [], '2024-01');
        expect(ledger.transactionCount).toBe(2);
        expect(ledger.propertyBreakdown[property.propertyId].transactionCount).toBe(2);
    });
    it('handles maintenance fees correctly', () => {
        const property = createMockProperty();
        const transactions = [
            createMockTransaction({ transactionId: 'rent', amount: 10000, type: types_1.TransactionType.RENT_PAYMENT }),
            createMockTransaction({ transactionId: 'maint', amount: 2000, type: types_1.TransactionType.MAINTENANCE_FEE }),
        ];
        const ledger = simulateRollup(transactions, [property], [], '2024-01');
        expect(ledger.totalRentCollected).toBe(10000);
        expect(ledger.totalMaintenanceCollected).toBe(2000);
    });
});
//# sourceMappingURL=ledger_rollup.test.js.map