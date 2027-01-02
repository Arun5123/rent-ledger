import { Timestamp } from 'firebase-admin/firestore';
/** Transaction type enum - must match Dart enums.dart */
export declare enum TransactionType {
    RENT_PAYMENT = "RENT_PAYMENT",
    MAINTENANCE_FEE = "MAINTENANCE_FEE",
    EB_BILL = "EB_BILL",
    WATER_BILL = "WATER_BILL",
    ADVANCE_RECEIVED = "ADVANCE_RECEIVED",
    ADVANCE_REFUND = "ADVANCE_REFUND",
    PROPERTY_EXPENSE = "PROPERTY_EXPENSE",
    OTHER = "OTHER",
    WAIVER = "WAIVER"
}
/** Category for transactions */
export declare enum TransactionCategory {
    INCOME = "INCOME",
    EXPENSE = "EXPENSE"
}
/** Tenant status enum */
export declare enum TenantStatus {
    ACTIVE = "ACTIVE",
    EXITED = "EXITED"
}
/** Property status enum */
export declare enum PropertyStatus {
    VACANT = "VACANT",
    OCCUPIED = "OCCUPIED",
    UNDER_MAINTENANCE = "UNDER_MAINTENANCE"
}
/** Helper function to check if a transaction type is a waiver */
export declare function isWaiver(type: string): boolean;
/** Firestore document data for LedgerTransaction */
export interface LedgerTransactionData {
    transactionId: string;
    propertyId: string;
    ownerId: string;
    tenantId?: string;
    tenantName?: string;
    type: string;
    category: string;
    amount: number;
    paymentMethod: string;
    billingPeriod: string; /** YYYY-MM format */
    periodStart?: Timestamp;
    periodEnd?: Timestamp;
    ebDetails?: unknown;
    expenseCategory?: string;
    recordedAt: Timestamp;
    createdBy: string;
    createdAt: Timestamp;
}
/** Property document data */
export interface PropertyData {
    propertyId: string;
    propertyName: string;
    address: string;
    city: string;
    baseRent: number;
    baseMaintenance: number;
    electricityBillingType: string;
    ratePerUnit: number;
    fixedEbAmount: number;
    currentEbMeterReading: number;
    isArchived?: boolean;
    createdAt: Timestamp;
    updatedAt: Timestamp;
}
/** Tenant exit details captured at move-out */
export interface ExitDetails {
    meterPhotoUrl?: string;
    finalMeterReading: number;
    previousMeterReading: number;
}
/** Tenant document data */
export interface TenantData {
    tenantId: string;
    propertyId: string;
    ownerId: string;
    name: string;
    phone: string;
    leaseStartDate: Timestamp;
    leaseEndDate?: Timestamp;
    status: string;
    advanceDepositAmount: number;
    rentOverride?: number;
    maintenanceOverride?: number;
    exitDetails?: ExitDetails;
    createdAt: Timestamp;
    updatedAt: Timestamp;
}
/** Device token document structure */
export interface DeviceTokenData {
    token: string;
    platform: 'android' | 'ios';
    createdAt: Timestamp;
    lastUsedAt?: Timestamp;
}
/** Property Ledger Summary - stored in breakdowns */
export interface PropertyLedgerSummaryData {
    propertyId: string;
    propertyName: string;
    rentCollected: number;
    maintenanceCollected: number;
    ebCollected: number;
    otherIncome: number;
    expenses: number;
    transactionCount: number;
}
/** Monthly Ledger document data - the rollup result */
export interface MonthlyLedgerData {
    period: string; /** YYYY-MM format - document ID */
    year: number;
    month: number;
    totalRentCollected: number;
    totalMaintenanceCollected: number;
    totalEbCollected: number;
    totalOtherIncome: number;
    totalExpensesIncurred: number;
    pendingDues: number;
    pendingTenantCount: number;
    propertyBreakdown: Record<string, PropertyLedgerSummaryData>;
    transactionCount: number;
    updatedAt: Timestamp;
}
/** Firestore collection paths */
export declare const fsPaths: {
    user: (uid: string) => string;
    properties: (uid: string) => string;
    property: (uid: string, propertyId: string) => string;
    transactions: (uid: string, propertyId: string) => string;
    monthlyLedgers: (uid: string) => string;
    tenant: (uid: string, propertyId: string, tenantId: string) => string;
};
