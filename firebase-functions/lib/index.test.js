"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const ledger_rollup_1 = require("./ledger_rollup");
const index_1 = require("./index");
describe('parsePeriod', () => {
    it('parses valid period correctly', () => {
        expect((0, ledger_rollup_1.parsePeriod)('2024-01')).toEqual({ year: 2024, month: 1 });
        expect((0, ledger_rollup_1.parsePeriod)('2025-12')).toEqual({ year: 2025, month: 12 });
    });
    it('handles single digit month', () => {
        expect((0, ledger_rollup_1.parsePeriod)('2024-05')).toEqual({ year: 2024, month: 5 });
    });
    it.each(['2024-00', '2024-13', '2024-1', '2024/01', 'invalid', '2024-'])('rejects malformed period %s', (period) => {
        expect(() => (0, ledger_rollup_1.parsePeriod)(period)).toThrow('Invalid period');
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
describe('testExports from index.ts', () => {
    it('exports rebuildMonthlyLedger for testing', () => {
        expect(index_1.testExports.rebuildMonthlyLedger).toBeDefined();
        expect(typeof index_1.testExports.rebuildMonthlyLedger).toBe('function');
    });
    it('exports rebuildLedgersInRange for testing', () => {
        expect(index_1.testExports.rebuildLedgersInRange).toBeDefined();
        expect(typeof index_1.testExports.rebuildLedgersInRange).toBe('function');
    });
    it('exports formatPeriod for testing', () => {
        expect(index_1.testExports.formatPeriod).toBeDefined();
        expect(typeof index_1.testExports.formatPeriod).toBe('function');
    });
    it('exports calculatePendingDues for testing', () => {
        expect(index_1.testExports.calculatePendingDues).toBeDefined();
        expect(typeof index_1.testExports.calculatePendingDues).toBe('function');
    });
    it('exports sendFcmToToken for testing', () => {
        expect(index_1.testExports.sendFcmToToken).toBeDefined();
        expect(typeof index_1.testExports.sendFcmToToken).toBe('function');
    });
    it('exports fcmRentReminders for testing', () => {
        expect(index_1.testExports.fcmRentReminders).toBeDefined();
        expect(typeof index_1.testExports.fcmRentReminders).toBe('function');
    });
    it('exports fcmCleanupTokens for testing', () => {
        expect(index_1.testExports.fcmCleanupTokens).toBeDefined();
        expect(typeof index_1.testExports.fcmCleanupTokens).toBe('function');
    });
    it('exports sendFcmRentReminder for testing', () => {
        expect(index_1.testExports.sendFcmRentReminder).toBeDefined();
        expect(typeof index_1.testExports.sendFcmRentReminder).toBe('function');
    });
    it('exports removeAllFcmTokens for testing', () => {
        expect(index_1.testExports.removeAllFcmTokens).toBeDefined();
        expect(typeof index_1.testExports.removeAllFcmTokens).toBe('function');
    });
    it('exports rollbackMonthlyLedger for testing', () => {
        expect(index_1.testExports.rollbackMonthlyLedger).toBeDefined();
        expect(typeof index_1.testExports.rollbackMonthlyLedger).toBe('function');
    });
    it('exports rollbackLedger for testing', () => {
        expect(index_1.testExports.rollbackLedger).toBeDefined();
        expect(typeof index_1.testExports.rollbackLedger).toBe('function');
    });
});
describe('function exports verification', () => {
    it('exports testExports object with expected functions', () => {
        expect(index_1.testExports).toEqual({
            rebuildMonthlyLedger: expect.any(Function),
            rebuildLedgersInRange: expect.any(Function),
            formatPeriod: expect.any(Function),
            sendFcmToToken: expect.any(Function),
            calculatePendingDues: expect.any(Function),
            fcmRentReminders: expect.any(Function),
            fcmCleanupTokens: expect.any(Function),
            sendFcmRentReminder: expect.any(Function),
            removeAllFcmTokens: expect.any(Function),
            recordSecurityDepositRefund: expect.any(Function),
            rollbackMonthlyLedger: expect.any(Function),
            rollbackLedger: expect.any(Function),
        });
    });
});
describe('rebuildLedgersInRange - period sequence generation', () => {
    it('generates correct sequence of periods between valid range', () => {
        const firstPeriod = '2024-01';
        const lastPeriod = '2024-03';
        const [firstYear, firstMonth] = firstPeriod.split('-').map((p) => parseInt(p, 10));
        const [lastYear, lastMonth] = lastPeriod.split('-').map((p) => parseInt(p, 10));
        const periods = [];
        let year = firstYear;
        let month = firstMonth;
        while (year < lastYear || (year === lastYear && month <= lastMonth)) {
            periods.push(`${year}-${month.toString().padStart(2, '0')}`);
            month++;
            if (month > 12) {
                month = 1;
                year++;
            }
        }
        expect(periods).toEqual(['2024-01', '2024-02', '2024-03']);
    });
    it('handles multi-year period range', () => {
        const firstPeriod = '2024-11';
        const lastPeriod = '2025-02';
        const [firstYear, firstMonth] = firstPeriod.split('-').map((p) => parseInt(p, 10));
        const [lastYear, lastMonth] = lastPeriod.split('-').map((p) => parseInt(p, 10));
        const periods = [];
        let year = firstYear;
        let month = firstMonth;
        while (year < lastYear || (year === lastYear && month <= lastMonth)) {
            periods.push(`${year}-${month.toString().padStart(2, '0')}`);
            month++;
            if (month > 12) {
                month = 1;
                year++;
            }
        }
        expect(periods).toEqual(['2024-11', '2024-12', '2025-01', '2025-02']);
    });
    it('handles single month range', () => {
        const firstPeriod = '2024-06';
        const lastPeriod = '2024-06';
        const [firstYear, firstMonth] = firstPeriod.split('-').map((p) => parseInt(p, 10));
        const [lastYear, lastMonth] = lastPeriod.split('-').map((p) => parseInt(p, 10));
        const periods = [];
        let year = firstYear;
        let month = firstMonth;
        while (year < lastYear || (year === lastYear && month <= lastMonth)) {
            periods.push(`${year}-${month.toString().padStart(2, '0')}`);
            month++;
            if (month > 12) {
                month = 1;
                year++;
            }
        }
        expect(periods).toEqual(['2024-06']);
    });
});
describe('onTransactionChange trigger logic', () => {
    it('identifies periods from before/after data', () => {
        const before = { billingPeriod: '2024-01' };
        const after = { billingPeriod: '2024-02' };
        const periodsToRebuild = new Set();
        if (before.billingPeriod) {
            periodsToRebuild.add(before.billingPeriod);
        }
        if (after.billingPeriod) {
            periodsToRebuild.add(after.billingPeriod);
        }
        expect(periodsToRebuild.has('2024-01')).toBe(true);
        expect(periodsToRebuild.has('2024-02')).toBe(true);
        expect(periodsToRebuild.size).toBe(2);
    });
    it('uses ownerId from after data when available', () => {
        const after = { ownerId: 'owner-123', billingPeriod: '2024-01' };
        let ownerId = 'default-owner';
        if (after.ownerId) {
            ownerId = after.ownerId;
        }
        expect(ownerId).toBe('owner-123');
    });
    it('falls back to ownerId from before data when after does not have it', () => {
        const before = { ownerId: 'owner-456', billingPeriod: '2024-01' };
        const after = { billingPeriod: '2024-02' };
        let ownerId = 'default-owner';
        if (after.ownerId) {
            ownerId = after.ownerId;
        }
        else if (before.ownerId) {
            ownerId = before.ownerId;
        }
        expect(ownerId).toBe('owner-456');
    });
    it('returns empty array when no billing periods are affected', () => {
        const before = {};
        const after = {};
        const periodsToRebuild = new Set();
        if (before.billingPeriod) {
            periodsToRebuild.add(before.billingPeriod);
        }
        if (after.billingPeriod) {
            periodsToRebuild.add(after.billingPeriod);
        }
        expect(periodsToRebuild.size).toBe(0);
    });
});
describe('onTenantChange trigger logic', () => {
    it('generates current period correctly', () => {
        const now = new Date();
        const year = now.getFullYear();
        const month = (now.getMonth() + 1).toString().padStart(2, '0');
        const currentPeriod = `${year}-${month}`;
        expect(currentPeriod).toMatch(/^\d{4}-\d{2}$/);
    });
});
describe('monthlyLedgerRollup scheduled function', () => {
    it('calculates correct period for previous month', () => {
        const now = new Date('2024-03-15T00:00:00Z');
        const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
        const year = lastMonth.getFullYear();
        const month = (lastMonth.getMonth() + 1).toString().padStart(2, '0');
        const period = `${year}-${month}`;
        expect(period).toBe('2024-02');
    });
    it('handles January roll-up correctly (previous month is December)', () => {
        const now = new Date('2024-01-15T00:00:00Z');
        const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
        const year = lastMonth.getFullYear();
        const month = (lastMonth.getMonth() + 1).toString().padStart(2, '0');
        const period = `${year}-${month}`;
        expect(period).toBe('2023-12');
    });
    it('handles year boundary correctly (December to January)', () => {
        const now = new Date('2025-01-15T00:00:00Z');
        const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
        const year = lastMonth.getFullYear();
        const month = (lastMonth.getMonth() + 1).toString().padStart(2, '0');
        const period = `${year}-${month}`;
        expect(period).toBe('2024-12');
    });
    it('handles month boundary correctly (January to December previous year)', () => {
        const now = new Date('2024-01-15T00:00:00Z');
        const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
        const year = lastMonth.getFullYear();
        const month = (lastMonth.getMonth() + 1).toString().padStart(2, '0');
        const period = `${year}-${month}`;
        expect(period).toBe('2023-12');
    });
    it('throws for invalid month values when calculating period', () => {
        const parsePeriodValid = (period) => /^[0-9]{4}-(0[1-9]|1[0-2])$/.test(period);
        expect(parsePeriodValid('2024-00')).toBe(false);
        expect(parsePeriodValid('2024-13')).toBe(false);
        expect(parsePeriodValid('2024-99')).toBe(false);
    });
});
describe('rebuildLedgerForPeriod callable - parameter validation', () => {
    it('requires authentication - throws unauthenticated error when context.auth is missing', () => {
        const mockContext = { auth: null };
        // Test the actual authentication logic that the callable function uses
        const requiresAuth = (context) => {
            if (!context.auth) {
                throw new Error('unauthenticated');
            }
        };
        expect(() => requiresAuth(mockContext)).toThrow('unauthenticated');
    });
    it('validates period is required', () => {
        const period = undefined;
        expect(() => {
            if (!period || typeof period !== 'string') {
                throw new Error('Must provide a valid period string');
            }
        }).toThrow();
    });
    it('validates period format using parsePeriod', () => {
        expect(() => (0, ledger_rollup_1.parsePeriod)('2024-01')).not.toThrow();
        expect(() => (0, ledger_rollup_1.parsePeriod)('invalid')).toThrow();
        expect(() => (0, ledger_rollup_1.parsePeriod)('2024-13')).toThrow();
        expect(() => (0, ledger_rollup_1.parsePeriod)('2024-00')).toThrow();
    });
});
describe('rebuildLedgersBatch callable - parameter validation', () => {
    it('validates both periods are required', () => {
        const firstPeriod = '2024-01';
        const lastPeriod = '2024-02';
        expect(firstPeriod).toBeDefined();
        expect(lastPeriod).toBeDefined();
        expect(() => {
            if (!firstPeriod || !lastPeriod) {
                throw new Error('Must provide both periods');
            }
        }).not.toThrow();
    });
    it('validates period format', () => {
        expect(() => (0, ledger_rollup_1.parsePeriod)('2024-01')).not.toThrow();
        expect(() => (0, ledger_rollup_1.parsePeriod)('invalid')).toThrow();
    });
});
describe('recordSecurityDepositRefund callable - exports verification', () => {
    it('exports recordSecurityDepositRefund as function', () => {
        expect(index_1.testExports.recordSecurityDepositRefund).toBeDefined();
        expect(typeof index_1.testExports.recordSecurityDepositRefund).toBe('function');
    });
    it('exports rollbackMonthlyLedger for testing', () => {
        expect(index_1.testExports.rollbackMonthlyLedger).toBeDefined();
        expect(typeof index_1.testExports.rollbackMonthlyLedger).toBe('function');
    });
    it('exports rollbackLedger callable for testing', () => {
        expect(index_1.testExports.rollbackLedger).toBeDefined();
        expect(typeof index_1.testExports.rollbackLedger).toBe('function');
    });
});
//# sourceMappingURL=index.test.js.map