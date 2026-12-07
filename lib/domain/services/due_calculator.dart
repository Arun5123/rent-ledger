import 'dart:math' as math;

import '../../core/utils/formatters.dart';
import '../../core/utils/json_utils.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/property.dart';

import '../models/report.dart';
import '../models/tenant.dart';

/// Represents expected vs paid for a single billing period.
class _PeriodBalance {
  _PeriodBalance(this.period, this.expected);
  final String period;
  double expected;
  double paid = 0.0;
  double get due => math.max(0.0, expected - paid);
}

/// Calculates outstanding rent, maintenance and electricity dues.
///
/// This service is pure so dashboard views, reminders and detail screens use
/// exactly the same billing-period rules without introducing data access.
abstract final class DueCalculator {
  static List<TenantDue> forActiveTenants({
    required List<Property> properties,
    required List<Tenant> tenants,
    required List<LedgerTransaction> transactions,
    required DateTime month,
  }) {
    final visible = properties.where((property) => !property.isArchived);
    final archivedIds = properties
        .where((property) => property.isArchived)
        .map((property) => property.propertyId)
        .toSet();
    final dues = <TenantDue>[];
    for (final tenant in tenants.where((tenant) => tenant.isActive)) {
      if (archivedIds.contains(tenant.propertyId)) continue;
      final property = visible.firstWhere(
        (candidate) => candidate.propertyId == tenant.propertyId,
        orElse: () => Property(
          propertyId: tenant.propertyId,
          propertyName: 'Property',
          address: '',
          city: '',
          createdAt: month,
          updatedAt: month,
        ),
      );
      final due = forTenant(
        tenant: tenant,
        property: property,
        transactions: transactions,
        month: month,
      );
      if (due != null && due.dueAmount > 0.5) dues.add(due);
    }
    dues.sort((a, b) => b.dueAmount.compareTo(a.dueAmount));
    return dues;
  }

  static TenantDue? forTenant({
    required Tenant tenant,
    required Property property,
    required List<LedgerTransaction> transactions,
    required DateTime month,
  }) {
    final refStart = Formatters.monthStart(month);
    final refEnd = Formatters.monthEnd(month);

    if (!tenant.isActive) return null;
    final leaseStart = Formatters.monthStart(tenant.leaseStartDate);
    if (leaseStart.isAfter(refEnd)) return null;

    // Determine if tenant has rent revisions
    final hasRevisions = tenant.rentRevisions.isNotEmpty;
    
    double rent;
    double maintenance;
    
    if (hasRevisions) {
      // Use rent revisions for time-based rate resolution
      final baseRent = property.baseRent;
      final baseMaintenance = property.baseMaintenance;
      final rates = tenant.rateFor(
        baseRent: baseRent,
        baseMaintenance: baseMaintenance,
        billingPeriod: Formatters.periodKey(refStart),
      );
      rent = rates.$1;
      maintenance = rates.$2;
    } else {
      // Legacy behavior: use overrides or property defaults
      rent = tenant.rentFor(property.baseRent);
      maintenance = tenant.maintenanceFor(property.baseMaintenance);
    }

    final monthlyRent = JsonUtils.money(rent + maintenance);
    final fixedEb =
        property.electricityBillingType == ElectricityBillingType.FIXED
            ? property.fixedEbAmount
            : 0.0;

    // Build period balances for all months from lease start to reference month.
    final periodBalances = <_PeriodBalance>[];
    var cursor = leaseStart;
    while (!cursor.isAfter(refStart)) {
      final period = Formatters.periodKey(cursor);
      periodBalances.add(_PeriodBalance(period, _monthlyExpected(
        tenant: tenant,
        property: property,
        billDate: cursor,
      )));
      cursor = DateTime(cursor.year, cursor.month + 1);
    }

    // First pass: calculate expected amounts per period based on EB bills and waivers.
    for (final period in periodBalances) {
      var ebRaised = 0.0;
      var waived = 0.0;
      for (final txn in transactions) {
        if (txn.tenantId != tenant.tenantId) continue;
        if (txn.recordedAt.isAfter(refEnd)) continue;
        if (txn.billingPeriod != period.period) continue;

        if (txn.isWaiver) {
          waived += txn.ledgerAmount;
        } else if (txn.type == TransactionType.EB_BILL && txn.isIncome) {
          ebRaised += txn.ledgerAmount;
        }
      }

      final expectedEb = fixedEb > 0 ? fixedEb : ebRaised;
      period.expected = math.max(0.0, period.expected + expectedEb - waived);
    }

    // Collect all income transactions (rent, maintenance, EB) to be allocated.
    final incomeTxns = transactions.where((txn) {
      if (txn.tenantId != tenant.tenantId) return false;
      if (txn.recordedAt.isAfter(refEnd)) return false;
      if (txn.isReversal) return false;
      if (!txn.isIncome) return false;
      final type = txn.type;
      return type == TransactionType.RENT_PAYMENT ||
          type == TransactionType.MAINTENANCE_FEE ||
          (type == TransactionType.EB_BILL && txn.isIncome);
    }).toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

    // Second pass: allocate payments to oldest periods first.
    // This ensures late payments are applied against the oldest unpaid months.
    for (final txn in incomeTxns) {
      var amount = txn.ledgerAmount;
      // Apply payment to oldest unpaid periods first.
      for (final period in periodBalances) {
        if (amount <= 0) break;
        if (period.due > 0) {
          final toApply = math.min(amount, period.due);
          period.paid += toApply;
          amount -= toApply;
        }
      }
    }

    final duePeriods = <String>[];
    var totalDue = 0.0;
    var totalExpected = 0.0;
    var totalPaid = 0.0;

    for (final period in periodBalances) {
      final periodDue = period.due;
      totalExpected += period.expected;
      totalPaid += period.paid;
      if (periodDue > 0.5) {
        totalDue += periodDue;
        duePeriods.add(period.period);
      }
    }

    if (totalDue <= 0.5) return null;
    return TenantDue(
      propertyId: property.propertyId,
      propertyName: property.propertyName,
      tenantId: tenant.tenantId,
      tenantName: tenant.name,
      dueAmount: JsonUtils.money(totalDue),
      expectedAmount: JsonUtils.money(totalExpected),
      paidAmount: JsonUtils.money(totalPaid),
      remainingBalance: JsonUtils.money(totalDue),
      monthlyRent: monthlyRent,
      duePeriods: duePeriods,
      phone: tenant.phone.isEmpty ? null : tenant.phone,
    );
  }

  /// Computes the expected amount (rent + maintenance) for a single billing period.
  /// 
  /// Considers rent revisions if present on the tenant.
  static double _monthlyExpected({
    required Tenant tenant,
    required Property property,
    required DateTime billDate,
  }) {
    final periodKey = Formatters.periodKey(billDate);
    
    if (tenant.rentRevisions.isNotEmpty) {
      final rates = tenant.rateFor(
        baseRent: property.baseRent,
        baseMaintenance: property.baseMaintenance,
        billingPeriod: periodKey,
      );
      return rates.$1 + rates.$2;
    }
    
    return tenant.rentFor(property.baseRent) +
        tenant.maintenanceFor(property.baseMaintenance);
  }
}
