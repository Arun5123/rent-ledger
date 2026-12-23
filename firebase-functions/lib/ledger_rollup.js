"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.parsePeriod = parsePeriod;
exports.deduplicateTransactions = deduplicateTransactions;
exports.formatPeriod = formatPeriod;
exports.isIncome = isIncome;
exports.isRecurringIncome = isRecurringIncome;
exports.isWaiverType = isWaiverType;
exports.calculatePendingDues = calculatePendingDues;
exports.rebuildMonthlyLedger = rebuildMonthlyLedger;
exports.rollbackMonthlyLedger = rollbackMonthlyLedger;
exports.rebuildLedgersInRange = rebuildLedgersInRange;
const firestore_1 = require("firebase-admin/firestore");
const types_1 = require("./types");
/** Helper to parse YYYY-MM string to year, month */
function parsePeriod(period) {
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
function deduplicateTransactions(transactions) {
    return Array.from(new Map(transactions.map((transaction, index) => [
        transaction.transactionId
            ? `${transaction.propertyId}:${transaction.transactionId}`
            : `${transaction.propertyId}-${index}`,
        transaction,
    ])).values());
}
/** Helper to format year-month from date */
function formatPeriod(date) {
    const year = date.getFullYear();
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    return `${year}-${month}`;
}
/** Check if a transaction is income */
function isIncome(category) {
    return category === types_1.TransactionCategory.INCOME;
}
/** Check if transaction contributes to "rent collected" metrics */
function isRecurringIncome(type) {
    return [
        types_1.TransactionType.RENT_PAYMENT,
        types_1.TransactionType.MAINTENANCE_FEE,
        types_1.TransactionType.EB_BILL,
        types_1.TransactionType.WATER_BILL,
    ].includes(type);
}
/** Check if transaction is a waiver */
function isWaiverType(type) {
    return type === types_1.TransactionType.WAIVER;
}
/** Calculate pending dues for a tenant */
function calculatePendingDues(tenant, property, transactions, targetPeriod) {
    const { leaseStartDate, status } = tenant;
    if (status !== types_1.TenantStatus.ACTIVE) {
        return { pendingDues: 0, isOverdue: false };
    }
    const leaseStart = leaseStartDate.toDate();
    const periodParts = targetPeriod.split('-').map((p) => parseInt(p, 10));
    const periodEnd = new Date(periodParts[0], periodParts[1], 0); // Last day of month
    // Tenant's lease must have started
    if (leaseStart > periodEnd) {
        return { pendingDues: 0, isOverdue: false };
    }
    // Calculate expected rent for the period
    const daysInPeriod = periodEnd.getDate();
    const daysOccupied = leaseStart.getFullYear() === periodParts[0] &&
        leaseStart.getMonth() + 1 === periodParts[1]
        ? periodEnd.getDate() - leaseStart.getDate() + 1
        : periodEnd.getDate();
    // Use override values if present
    const baseRent = tenant.rentOverride ?? property.baseRent;
    const baseMaintenance = tenant.maintenanceOverride ?? property.baseMaintenance;
    const dailyRent = (baseRent + baseMaintenance) / daysInPeriod;
    const expectedRent = dailyRent * daysOccupied;
    // Calculate what's been collected
    const collected = transactions
        .filter((t) => t.tenantId === tenant.tenantId)
        .filter((t) => [types_1.TransactionType.RENT_PAYMENT, types_1.TransactionType.MAINTENANCE_FEE].includes(t.type))
        .reduce((sum, t) => sum + t.amount, 0);
    const pendingDues = Math.max(0, expectedRent - collected);
    return { pendingDues, isOverdue: pendingDues > 0.5 };
}
/** Get the current stored ledger for comparison (for idempotency) */
async function getCurrentLedger(db, uid, period) {
    const docRef = db.collection(types_1.fsPaths.monthlyLedgers(uid)).doc(period);
    const snap = await docRef.get();
    if (!snap.exists) {
        return null;
    }
    const data = snap.data();
    return {
        ...data,
        // Keep updatedAt as Timestamp - compare using toDate().getTime()
        updatedAt: data.updatedAt,
    };
}
/** Compare two Timestamps by converting to milliseconds */
function compareTimestamps(ts1, ts2) {
    return ts1.toDate().getTime() >= ts2.toDate().getTime();
}
/** Check if the ledger is already up-to-date (idempotency check) */
async function isLedgerCurrent(db, uid, period, newUpdatedAt) {
    const current = await getCurrentLedger(db, uid, period);
    if (!current) {
        return false; // No existing ledger, so this is a new write (not redundant)
    }
    // If existing ledger was updated at or after the new data timestamp, it's current
    return compareTimestamps(current.updatedAt, newUpdatedAt);
}
/** Main rollup function - calculates MonthlyLedger from transactions */
async function rebuildMonthlyLedger(db, uid, period) {
    const { year, month } = parsePeriod(period);
    // Fetch all properties for this user
    const propertiesSnap = await db
        .collection(types_1.fsPaths.properties(uid))
        .where('isArchived', '==', false)
        .get();
    const properties = {};
    for (const doc of propertiesSnap.docs) {
        const data = doc.data();
        properties[data.propertyId] = data;
    }
    // Fetch all transactions across all properties for the period
    const transactions = [];
    for (const propId of Object.keys(properties)) {
        const txnCol = db.collection(types_1.fsPaths.transactions(uid, propId));
        // Query by billing period (YYYY-MM format)
        const txnSnap = await txnCol.where('billingPeriod', '==', period).get();
        txnSnap.forEach((doc) => {
            transactions.push(doc.data());
        });
    }
    // Keep the rollup scoped to the requested period and protect against
    // duplicate reads in legacy data.
    const periodTransactions = deduplicateTransactions(transactions);
    // Fetch tenants for pending dues calculation
    const tenants = {};
    for (const propId of Object.keys(properties)) {
        const tenantCol = db.collection(`users/${uid}/properties/${propId}/tenants`);
        const tenantSnap = await tenantCol.get();
        tenantSnap.forEach((doc) => {
            const data = doc.data();
            tenants[doc.id] = data;
        });
    }
    // Aggregate by property
    const propertyBreakdown = {};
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
        if (!propertyBreakdown[propId])
            continue;
        const summary = propertyBreakdown[propId];
        txnCount++;
        if (isWaiverType(txn.type)) {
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
                if (isIncome(txn.category)) {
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
    // Calculate pending dues for active tenants
    let pendingDues = 0;
    let pendingTenantCount = 0;
    for (const tenant of Object.values(tenants)) {
        const prop = properties[tenant.propertyId];
        if (!prop)
            continue;
        const tenantTxns = periodTransactions.filter((t) => t.tenantId === tenant.tenantId);
        const { pendingDues: due } = calculatePendingDues(tenant, prop, tenantTxns, period);
        if (due > 0.5) {
            pendingDues += due;
            pendingTenantCount++;
        }
    }
    // Build the monthly ledger
    const ledger = {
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
        updatedAt: firestore_1.Timestamp.now(),
    };
    // Idempotency check: skip if ledger is already up-to-date
    const newUpdatedAt = ledger.updatedAt;
    const isCurrent = await isLedgerCurrent(db, uid, period, newUpdatedAt);
    if (isCurrent) {
        // Return the existing ledger instead of overwriting
        const existingDoc = db.collection(types_1.fsPaths.monthlyLedgers(uid)).doc(period);
        const existingSnap = await existingDoc.get();
        if (existingSnap.exists) {
            const existingData = existingSnap.data();
            return {
                ...existingData,
                // Ensure updatedAt is preserved as Timestamp
                updatedAt: existingData.updatedAt,
            };
        }
        return null;
    }
    // Store version for rollback before writing
    await storeLedgerVersion(db, uid, period, ledger, 1);
    // Write to Firestore (only if not idempotent skip)
    await db.collection(types_1.fsPaths.monthlyLedgers(uid)).doc(period).set(ledger);
    return ledger;
}
/** Store a version of the ledger for rollback purposes */
async function storeLedgerVersion(db, uid, period, ledger, version) {
    const logRef = db.collection('rollup_logs').doc();
    await logRef.set({
        period,
        version,
        action: 'save',
        uid,
        timestamp: firestore_1.Timestamp.now(),
        ledgerSnapshot: {
            period: ledger.period,
            year: ledger.year,
            month: ledger.month,
            totalRentCollected: ledger.totalRentCollected,
            totalMaintenanceCollected: ledger.totalMaintenanceCollected,
            totalEbCollected: ledger.totalEbCollected,
            totalOtherIncome: ledger.totalOtherIncome,
            totalExpensesIncurred: ledger.totalExpensesIncurred,
            pendingDues: ledger.pendingDues,
            pendingTenantCount: ledger.pendingTenantCount,
            propertyBreakdown: ledger.propertyBreakdown,
            transactionCount: ledger.transactionCount,
            updatedAt: ledger.updatedAt,
        },
    });
}
/** Rollback the monthly ledger to a previous version */
async function rollbackMonthlyLedger(db, uid, period, targetVersion) {
    const ledgerDoc = db.collection(types_1.fsPaths.monthlyLedgers(uid)).doc(period);
    const snap = await ledgerDoc.get();
    if (!snap.exists) {
        throw new Error(`No ledger found for period ${period}`);
    }
    const data = snap.data();
    // Query the rollup_logs collection for version history
    const logsSnap = await db
        .collection('rollup_logs')
        .where('period', '==', period)
        .orderBy('version', 'desc')
        .limit(targetVersion + 1)
        .get();
    if (logsSnap.empty) {
        throw new Error(`No rollback version ${targetVersion} found for period ${period}`);
    }
    const logs = logsSnap.docs;
    if (targetVersion >= logs.length) {
        throw new Error(`Version ${targetVersion} out of range. Available versions: ${logs.length}`);
    }
    const targetLog = logs[targetVersion];
    const logData = targetLog.data();
    const previousLedger = logData.ledgerSnapshot;
    // Restore the previous ledger
    await ledgerDoc.set(previousLedger);
    // Log the rollback
    await db.collection('rollup_logs').add({
        period,
        version: targetVersion + 1, // Next version after rollback
        action: 'rollback',
        rolledBackToVersion: targetVersion,
        uid,
        timestamp: firestore_1.Timestamp.now(),
    });
    return previousLedger;
}
/** Batch rollup for all months in a given date range */
async function rebuildLedgersInRange(db, uid, firstPeriod, lastPeriod) {
    const { year: firstYear, month: firstMonth } = parsePeriod(firstPeriod);
    const { year: lastYear, month: lastMonth } = parsePeriod(lastPeriod);
    const results = [];
    let year = firstYear;
    let month = firstMonth;
    while (year < lastYear || (year === lastYear && month <= lastMonth)) {
        const period = `${year}-${month.toString().padStart(2, '0')}`;
        try {
            await rebuildMonthlyLedger(db, uid, period);
            results.push(period);
        }
        catch (error) {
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
//# sourceMappingURL=ledger_rollup.js.map