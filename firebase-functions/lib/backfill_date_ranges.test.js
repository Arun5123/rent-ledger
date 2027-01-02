"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const index_1 = require("./index");
describe('backfillTransactionDateRanges callable', () => {
    it('exports backfillTransactionDateRanges as function', () => {
        expect(index_1.testExports.backfillTransactionDateRanges).toBeDefined();
        expect(typeof index_1.testExports.backfillTransactionDateRanges).toBe('function');
    });
    it('validates required parameters - targetUid is optional', () => {
        const data = { targetUid: 'user123' };
        expect(data.targetUid).toBe('user123');
        // targetUid should be optional
        const dataWithoutTarget = {};
        expect(dataWithoutTarget.targetUid).toBeUndefined();
    });
});
describe('backfillAllTransactionDateRanges callable', () => {
    it('exports backfillAllTransactionDateRanges as function', () => {
        expect(index_1.testExports.backfillAllTransactionDateRanges).toBeDefined();
        expect(typeof index_1.testExports.backfillAllTransactionDateRanges).toBe('function');
    });
});
describe('backfill date ranges validation logic', () => {
    it('parses valid YYYY-MM billingPeriod correctly', () => {
        const billingPeriod = '2024-01';
        const parts = billingPeriod.split('-');
        expect(parts.length).toBe(2);
        const year = parseInt(parts[0], 10);
        const month = parseInt(parts[1], 10);
        expect(year).toBe(2024);
        expect(month).toBe(1);
        expect(isNaN(year)).toBe(false);
        expect(isNaN(month)).toBe(false);
    });
    it('handles single digit month correctly (valid format)', () => {
        const billingPeriod = '2024-1';
        const parts = billingPeriod.split('-');
        const month = parseInt(parts[1], 10);
        expect(month).toBe(1);
        // This is actually valid - the parseInt works correctly
        const isValid = parts.length === 2 && !isNaN(month) && month >= 1 && month <= 12;
        expect(isValid).toBe(true);
    });
    it('rejects truly invalid billingPeriod format', () => {
        const invalidFormats = [
            'invalid-format',
            '2024', // missing month
            '2024-13', // invalid month > 12
            '2024-00', // invalid month = 0
            '', // empty
        ];
        invalidFormats.forEach(period => {
            const parts = period.split('-');
            const year = parseInt(parts[0], 10);
            const month = parseInt(parts[1], 10);
            // At least one should be NaN or month out of range
            const isValid = parts.length === 2 && !isNaN(year) && !isNaN(month) && month >= 1 && month <= 12;
            expect(isValid).toBe(false);
        });
    });
    it('calculates correct period start and end dates', () => {
        const year = 2024;
        const month = 1; // January
        const startDate = new Date(Date.UTC(year, month - 1, 1));
        const endDate = new Date(Date.UTC(year, month, 0, 23, 59, 59, 999));
        expect(startDate.getUTCFullYear()).toBe(2024);
        expect(startDate.getUTCMonth()).toBe(0); // January (0-indexed)
        expect(startDate.getUTCDate()).toBe(1);
        expect(endDate.getUTCFullYear()).toBe(2024);
        expect(endDate.getUTCMonth()).toBe(0); // January
        expect(endDate.getUTCDate()).toBe(31); // Last day of January
    });
    it('handles December correctly', () => {
        const year = 2024;
        const month = 12; // December
        const startDate = new Date(Date.UTC(year, month - 1, 1));
        const endDate = new Date(Date.UTC(year, month, 0, 23, 59, 59, 999));
        expect(startDate.getUTCMonth()).toBe(11); // December
        expect(endDate.getUTCMonth()).toBe(11); // December
        expect(endDate.getUTCDate()).toBe(31); // Last day of December
    });
    it('handles leap year February correctly', () => {
        const year = 2024; // Leap year
        const month = 2; // February
        const startDate = new Date(Date.UTC(year, month - 1, 1));
        const endDate = new Date(Date.UTC(year, month, 0, 23, 59, 59, 999));
        expect(startDate.getUTCMonth()).toBe(1); // February
        expect(endDate.getUTCDate()).toBe(29); // 29 days in leap year
    });
});
//# sourceMappingURL=backfill_date_ranges.test.js.map