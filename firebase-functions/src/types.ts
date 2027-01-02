import { Timestamp } from 'firebase-admin/firestore';

/** Transaction type enum - must match Dart enums.dart */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export enum TransactionType {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  RENT_PAYMENT = 'RENT_PAYMENT',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  MAINTENANCE_FEE = 'MAINTENANCE_FEE',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  EB_BILL = 'EB_BILL',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  WATER_BILL = 'WATER_BILL',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  ADVANCE_RECEIVED = 'ADVANCE_RECEIVED',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  ADVANCE_REFUND = 'ADVANCE_REFUND',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  PROPERTY_EXPENSE = 'PROPERTY_EXPENSE',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  OTHER = 'OTHER',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  WAIVER = 'WAIVER',
}

/** Category for transactions */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export enum TransactionCategory {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  INCOME = 'INCOME',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  EXPENSE = 'EXPENSE',
}

/** Tenant status enum */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export enum TenantStatus {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  ACTIVE = 'ACTIVE',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  EXITED = 'EXITED',
}

/** Property status enum */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export enum PropertyStatus {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  VACANT = 'VACANT',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  OCCUPIED = 'OCCUPIED',
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  UNDER_MAINTENANCE = 'UNDER_MAINTENANCE',
}

/** Helper function to check if a transaction type is a waiver */
export function isWaiver(type: string): boolean {
  return type === TransactionType.WAIVER;
}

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
export const fsPaths = {
  user: (uid: string) => `users/${uid}`,
  properties: (uid: string) => `users/${uid}/properties`,
  property: (uid: string, propertyId: string) =>
    `users/${uid}/properties/${propertyId}`,
  transactions: (uid: string, propertyId: string) =>
    `users/${uid}/properties/${propertyId}/transactions`,
  monthlyLedgers: (uid: string) => `users/${uid}/monthly_ledgers`,
  tenant: (uid: string, propertyId: string, tenantId: string) =>
    `users/${uid}/properties/${propertyId}/tenants/${tenantId}`,
};
