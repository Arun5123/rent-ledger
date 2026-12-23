import { Firestore } from 'firebase-admin/firestore';
import { LedgerTransactionData, PropertyData, TenantData, MonthlyLedgerData } from './types';
/** Helper to parse YYYY-MM string to year, month */
export declare function parsePeriod(period: string): {
    year: number;
    month: number;
};
/** Remove duplicate transaction documents before aggregating a period. */
export declare function deduplicateTransactions(transactions: LedgerTransactionData[]): LedgerTransactionData[];
/** Helper to format year-month from date */
export declare function formatPeriod(date: Date): string;
/** Check if a transaction is income */
export declare function isIncome(category: string): boolean;
/** Check if transaction contributes to "rent collected" metrics */
export declare function isRecurringIncome(type: string): boolean;
/** Check if transaction is a waiver */
export declare function isWaiverType(type: string): boolean;
/** Calculate pending dues for a tenant */
export declare function calculatePendingDues(tenant: TenantData, property: PropertyData, transactions: LedgerTransactionData[], targetPeriod: string): {
    pendingDues: number;
    isOverdue: boolean;
};
/** Main rollup function - calculates MonthlyLedger from transactions */
export declare function rebuildMonthlyLedger(db: Firestore, uid: string, period: string): Promise<MonthlyLedgerData | null>;
/** Rollback the monthly ledger to a previous version */
export declare function rollbackMonthlyLedger(db: Firestore, uid: string, period: string, targetVersion: number): Promise<MonthlyLedgerData | null>;
/** Batch rollup for all months in a given date range */
export declare function rebuildLedgersInRange(db: Firestore, uid: string, firstPeriod: string, lastPeriod: string): Promise<string[]>;
