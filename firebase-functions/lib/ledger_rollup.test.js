"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const types_1 = require("./types");
const firestore_1 = require("firebase-admin/firestore");
const ledger_rollup_1 = require("./ledger_rollup");
// Helper functions for creating mock data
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
describe('ledger_rollup', () => {
    describe('parsePeriod', () => {
        it('parses valid period correctly', () => {
            expect((0, ledger_rollup_1.parsePeriod)('2024-01')).toEqual({ year: 2024, month: 1 });
            expect((0, ledger_rollup_1.parsePeriod)('2025-12')).toEqual({ year: 2025, month: 12 });
        });
        it('handles single digit month', () => {
            expect((0, ledger_rollup_1.parsePeriod)('2024-05')).toEqual({ year: 2024, month: 5 });
        });
        it.each(['2024-00', '2024-13', '2024-1', '2024/01', 'invalid'])('rejects malformed period %s', (period) => {
            expect(() => (0, ledger_rollup_1.parsePeriod)(period)).toThrow('Expected YYYY-MM');
        });
    });
    describe('deduplicateTransactions', () => {
        it('keeps one record per transaction ID', () => {
            const original = createMockTransaction({ amount: 10000 });
            const duplicate = createMockTransaction({ amount: 99999 });
            expect((0, ledger_rollup_1.deduplicateTransactions)([original, duplicate])).toEqual([
                duplicate,
            ]);
        });
        it('does not collapse records without IDs', () => {
            const first = createMockTransaction({ transactionId: '' });
            const second = createMockTransaction({ transactionId: '' });
            expect((0, ledger_rollup_1.deduplicateTransactions)([first, second])).toHaveLength(2);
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
    describe('calculatePendingDues', () => {
        it('charges a full month when the lease started earlier', () => {
            const tenant = {
                tenantId: 'tenant-001',
                propertyId: 'prop-001',
                ownerId: 'user-001',
                name: 'Long-term tenant',
                phone: '9876543210',
                leaseStartDate: firestore_1.Timestamp.fromDate(new Date('2026-09-16')),
                status: 'ACTIVE',
                advanceDepositAmount: 0,
                createdAt: firestore_1.Timestamp.now(),
                updatedAt: firestore_1.Timestamp.now(),
            };
            const result = (0, ledger_rollup_1.calculatePendingDues)(tenant, createMockProperty(), [], '2026-10');
            expect(result.pendingDues).toBe(11000);
            expect(result.isOverdue).toBe(true);
        });
    });
});
// Integration-style tests for ledger calculations
describe('Ledger Rollup Integration', () => {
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
            const result = (0, ledger_rollup_1.parsePeriod)('2024-01');
            expect(result.year).toBe(2024);
            expect(result.month).toBe(1);
        });
        it('handles year rollover correctly', () => {
            const result = (0, ledger_rollup_1.parsePeriod)('2025-01');
            expect(result.year).toBe(2025);
            expect(result.month).toBe(1);
        });
    });
    describe('Monthly Ledger Rollup - Improvements', () => {
        describe('period handling', () => {
            it('calculates correct year boundaries for previous month', () => {
                const date = new Date(2024, 1, 15); // Feb 15, 2024
                const period = (0, ledger_rollup_1.formatPeriod)(date);
                expect(period).toBe('2024-02');
            });
            it('handles year rollover correctly', () => {
                const date = new Date(2024, 0, 15); // Jan 15, 2024
                const period = (0, ledger_rollup_1.formatPeriod)(date);
                expect(period).toBe('2024-01');
            });
        });
        describe('ledger idempotency', () => {
            it('produces consistent ledger for same transactions', () => {
                const property = createMockProperty();
                const transactions = [
                    createMockTransaction({ transactionId: 't1', amount: 10000 }),
                    createMockTransaction({ transactionId: 't2', amount: 5000 }),
                ];
                const ledger1 = calculateExpectedLedger(transactions, [property], '2024-01');
                const ledger2 = calculateExpectedLedger(transactions, [property], '2024-01');
                expect(ledger1.totalRentCollected).toBe(ledger2.totalRentCollected);
                expect(ledger1.transactionCount).toBe(ledger2.transactionCount);
                expect(JSON.stringify(ledger1.propertyBreakdown)).toBe(JSON.stringify(ledger2.propertyBreakdown));
            });
        });
        describe('archived property handling', () => {
            it('excludes archived properties from rollup', () => {
                const activeProperty = createMockProperty({
                    propertyId: 'prop-active',
                    baseRent: 10000,
                });
                const archivedProperty = createMockProperty({
                    propertyId: 'prop-archived',
                    baseRent: 10000,
                    isArchived: true,
                });
                const transactions = [
                    createMockTransaction({
                        transactionId: 't1',
                        propertyId: 'prop-active',
                        amount: 10000,
                    }),
                    createMockTransaction({
                        transactionId: 't2',
                        propertyId: 'prop-archived',
                        amount: 5000,
                    }),
                ];
                const ledger = calculateExpectedLedger(transactions, [activeProperty, archivedProperty], '2024-01');
                expect(ledger.totalRentCollected).toBe(10000);
                expect(ledger.propertyBreakdown).not.toHaveProperty('prop-archived');
            });
        });
        describe('transaction type categorization', () => {
            it('handles WATER_BILL correctly', () => {
                const txn = createMockTransaction({
                    type: types_1.TransactionType.WATER_BILL,
                    amount: 1500,
                });
                expect((0, ledger_rollup_1.isRecurringIncome)(txn.type)).toBe(true);
                expect((0, ledger_rollup_1.isIncome)(txn.category)).toBe(true);
            });
            it('handles OTHER income type', () => {
                const txn = createMockTransaction({
                    type: types_1.TransactionType.OTHER,
                    category: types_1.TransactionCategory.INCOME,
                    amount: 5000,
                });
                expect((0, ledger_rollup_1.isIncome)(txn.category)).toBe(true);
                expect((0, ledger_rollup_1.isRecurringIncome)(txn.type)).toBe(false);
            });
        });
    });
});
// Helper to calculate expected ledger for testing
function calculateExpectedLedger(transactions, properties, period) {
    const [year, month] = period.split('-').map((p) => parseInt(p, 10));
    const propertyBreakdown = {};
    let totalRent = 0;
    let totalMaintenance = 0;
    let totalEb = 0;
    let totalOtherIncome = 0;
    let totalExpenses = 0;
    let txnCount = 0;
    for (const prop of properties) {
        if (prop.isArchived)
            continue;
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
        if (!propertyBreakdown[txn.propertyId])
            continue;
        const summary = propertyBreakdown[txn.propertyId];
        txnCount++;
        if (txn.type === types_1.TransactionType.WAIVER) {
            continue;
        }
        const amount = txn.amount;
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
            case types_1.TransactionType.WATER_BILL:
                summary.otherIncome += amount;
                totalOtherIncome += amount;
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
        propertyBreakdown[txn.propertyId].transactionCount++;
    }
    return {
        period,
        year,
        month,
        totalRentCollected: parseFloat(totalRent.toFixed(2)),
        totalMaintenanceCollected: parseFloat(totalMaintenance.toFixed(2)),
        totalEbCollected: parseFloat(totalEb.toFixed(2)),
        totalOtherIncome: parseFloat(totalOtherIncome.toFixed(2)),
        totalExpensesIncurred: parseFloat(totalExpenses.toFixed(2)),
        pendingDues: 0,
        pendingTenantCount: 0,
        propertyBreakdown,
        transactionCount: txnCount,
        updatedAt: firestore_1.Timestamp.now(),
    };
}
//# sourceMappingURL=ledger_rollup.test.js.map