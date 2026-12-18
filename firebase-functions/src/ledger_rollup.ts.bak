import { Firestore, Timestamp } from 'firebase-admin/firestore';
import {
  LedgerTransactionData,
  PropertyData,
  TenantData,
  MonthlyLedgerData,
  PropertyLedgerSummaryData,
  TransactionType,
  TransactionCategory,
  TenantStatus,
  isWaiver,
  fsPaths,
} from './types';

/** Helper to parse YYYY-MM string to year, month */
export function parsePeriod(period: string): { year: number; month: number } {
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
    throw new Error(`Invalid period: ${period}. Expected YYYY-MM.`);
  }

  const parts = period.split('-');
  return {
    year: parseInt(parts[0], 10),
    month: parseInt(parts[1], 10),
  };
}

/** Remove duplicate transaction documents before aggregating a period. */
export function deduplicateTransactions(
  transactions: LedgerTransactionData[],
): LedgerTransactionData[] {
  return Array.from(
    new Map(
      transactions.map((transaction, index) => [
        transaction.transactionId
          ? `${transaction.propertyId}:${transaction.transactionId}`
          : `${transaction.propertyId}-${index}`,
        transaction,
      ]),
    ).values(),
  );
}

/** Helper to format year-month from date */
export function formatPeriod(date: Date): string {
  const year = date.getFullYear();
  const month = (date.getMonth() + 1).toString().padStart(2, '0');
  return `${year}-${month}`;
}

/** Check if a transaction is income */
export function isIncome(category: string): boolean {
  return category === TransactionCategory.INCOME;
}

/** Check if transaction contributes to "rent collected" metrics */
export function isRecurringIncome(type: string): boolean {
  return [
    TransactionType.RENT_PAYMENT,
    TransactionType.MAINTENANCE_FEE,
    TransactionType.EB_BILL,
    TransactionType.WATER_BILL,
  ].includes(type as TransactionType);
}

/** Calculate pending dues for a tenant */
export function calculatePendingDues(
  tenant: TenantData,
  property: PropertyData,
  transactions: LedgerTransactionData[],
  targetPeriod: string,
): { pendingDues: number; isOverdue: boolean } {
  const { leaseStartDate, status } = tenant;

  if (status !== TenantStatus.ACTIVE) {
    return { pendingDues: 0, isOverdue: false };
  }

  const leaseStart = leaseStartDate.toDate();
  const periodDate = targetPeriod.split('-').map((p) => parseInt(p, 10));
  const periodEnd = new Date(periodDate[0], periodDate[1], 0); // Last day of month

  // Tenant's lease must have started
  if (leaseStart > periodEnd) {
    return { pendingDues: 0, isOverdue: false };
  }

  // Calculate expected rent for the period
  const daysInPeriod = periodEnd.getDate();
  const daysOccupied =
    leaseStart.getFullYear() === periodDate[0] &&
    leaseStart.getMonth() + 1 === periodDate[1]
      ? periodEnd.getDate() - leaseStart.getDate() + 1
      : periodEnd.getDate();

  // Use override values if present
  const baseRent = tenant.rentOverride ?? property.baseRent;
  const baseMaintenance =
    tenant.maintenanceOverride ?? property.baseMaintenance;
  const dailyRent = (baseRent + baseMaintenance) / daysInPeriod;
  const expectedRent = dailyRent * daysOccupied;

  // Calculate what's been collected
  const collected = transactions
    .filter((t) => t.tenantId === tenant.tenantId)
    .filter((t) =>
      [TransactionType.RENT_PAYMENT, TransactionType.MAINTENANCE_FEE].includes(
        t.type as TransactionType,
      ),
    )
    .reduce((sum, t) => sum + t.amount, 0);

  const pendingDues = Math.max(0, expectedRent - collected);

  return { pendingDues, isOverdue: pendingDues > 0.5 };
}

/** Main rollup function - calculates MonthlyLedger from transactions */
export async function rebuildMonthlyLedger(
  db: Firestore,
  uid: string,
  period: string,
): Promise<MonthlyLedgerData | null> {
  const { year, month } = parsePeriod(period);

  // Fetch all properties for this user
  const propertiesSnap = await db
    .collection(fsPaths.properties(uid))
    .where('isArchived', '==', false)
    .get();

  const properties: Record<string, PropertyData> = {};
  for (const doc of propertiesSnap.docs) {
    const data = doc.data() as PropertyData;
    properties[data.propertyId] = data;
  }

  // Fetch all transactions across all properties for the period
  const transactions: LedgerTransactionData[] = [];

  for (const propId of Object.keys(properties)) {
    const txnCol = db.collection(fsPaths.transactions(uid, propId));

    // Query by billing period (YYYY-MM format)
    const txnSnap = await txnCol.where('billingPeriod', '==', period).get();

    txnSnap.forEach((doc) => {
      transactions.push(doc.data() as LedgerTransactionData);
    });
  }

  // Keep the rollup scoped to the requested period and protect against
  // duplicate reads in legacy data.
  const periodTransactions = deduplicateTransactions(transactions);

  // Fetch tenants for pending dues calculation
  const tenants: Record<string, TenantData> = {};
  for (const propId of Object.keys(properties)) {
    const tenantCol = db.collection(
      `users/${uid}/properties/${propId}/tenants`,
    );

    const tenantSnap = await tenantCol.get();
    tenantSnap.forEach((doc) => {
      const data = doc.data() as TenantData;
      tenants[doc.id] = data;
    });
  }

  // Aggregate by property
  const propertyBreakdown: Record<string, PropertyLedgerSummaryData> = {};

  for (const propId of Object.keys(properties)) {
    const prop = properties[propId];
    propertyBreakdown[propId] = {
      propertyId: propId,
      propertyName: prop.propertyName,
      rentCollected: 0,
      maintenanceCollected: 0,
      ebCollected: 0,
      otherIncome: 0,
      expenses: 0,
      transactionCount: 0,
    };
  }

  let totalRent = 0;
  let totalMaintenance = 0;
  let totalEb = 0;
  let totalOtherIncome = 0;
  let totalExpenses = 0;
  let txnCount = 0;

  for (const txn of periodTransactions) {
    const propId = txn.propertyId;

    // Skip if property not found
    if (!propertyBreakdown[propId]) continue;

    const summary = propertyBreakdown[propId];
    txnCount++;

    if (isWaiver(txn.type)) {
      // WAIVER counts but doesn't affect amounts
      continue;
    }

    const amount = txn.amount;

    // Update property breakdown
    switch (txn.type) {
    case TransactionType.RENT_PAYMENT:
      summary.rentCollected += amount;
      totalRent += amount;
      break;
    case TransactionType.MAINTENANCE_FEE:
      summary.maintenanceCollected += amount;
      totalMaintenance += amount;
      break;
    case TransactionType.EB_BILL:
      summary.ebCollected += amount;
      totalEb += amount;
      break;
    default:
      if (isIncome(txn.category)) {
        summary.otherIncome += amount;
        totalOtherIncome += amount;
      } else {
        summary.expenses += amount;
        totalExpenses += amount;
      }
    }

    propertyBreakdown[propId].transactionCount++;
  }

  // Calculate pending dues for active tenants
  let pendingDues = 0;
  let pendingTenantCount = 0;

  for (const tenant of Object.values(tenants)) {
    const prop = properties[tenant.propertyId];
    if (!prop) continue;

    const tenantTxns = periodTransactions.filter(
      (t) => t.tenantId === tenant.tenantId,
    );
    const { pendingDues: due } = calculatePendingDues(
      tenant,
      prop,
      tenantTxns,
      period,
    );

    if (due > 0.5) {
      pendingDues += due;
      pendingTenantCount++;
    }
  }

  // Build the monthly ledger
  const ledger: MonthlyLedgerData = {
    period,
    year,
    month,
    totalRentCollected: parseFloat(totalRent.toFixed(2)),
    totalMaintenanceCollected: parseFloat(totalMaintenance.toFixed(2)),
    totalEbCollected: parseFloat(totalEb.toFixed(2)),
    totalOtherIncome: parseFloat(totalOtherIncome.toFixed(2)),
    totalExpensesIncurred: parseFloat(totalExpenses.toFixed(2)),
    pendingDues: parseFloat(pendingDues.toFixed(2)),
    pendingTenantCount,
    propertyBreakdown,
    transactionCount: txnCount,
    updatedAt: Timestamp.now(),
  };

  // Write to Firestore
  await db.collection(fsPaths.monthlyLedgers(uid)).doc(period).set(ledger);

  return ledger;
}

/** Batch rollup for all months in a given date range */
export async function rebuildLedgersInRange(
  db: Firestore,
  uid: string,
  firstPeriod: string,
  lastPeriod: string,
): Promise<string[]> {
  const { year: firstYear, month: firstMonth } = parsePeriod(firstPeriod);
  const { year: lastYear, month: lastMonth } = parsePeriod(lastPeriod);

  const results: string[] = [];

  let year = firstYear;
  let month = firstMonth;

  while (year < lastYear || (year === lastYear && month <= lastMonth)) {
    const period = `${year}-${month.toString().padStart(2, '0')}`;
    try {
      await rebuildMonthlyLedger(db, uid, period);
      results.push(period);
    } catch (error) {
      console.error(`Failed to rollup ${period}:`, error);
      // Continue with other periods
    }

    month++;
    if (month > 12) {
      month = 1;
      year++;
    }
  }

  return results;
}
