import 'dart:math' as math;

import '../../core/utils/formatters.dart';
import '../../core/utils/json_utils.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/property.dart';
import '../models/report.dart';
import '../models/tenant.dart';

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

    final rent = tenant.rentFor(property.baseRent);
    final maintenance = tenant.maintenanceFor(property.baseMaintenance);
    final monthlyRent = JsonUtils.money(rent + maintenance);
    final fixedEb =
        property.electricityBillingType == ElectricityBillingType.FIXED
            ? property.fixedEbAmount
            : 0.0;

    final byPeriod = <String, List<LedgerTransaction>>{};
    for (final txn in transactions) {
      if (txn.tenantId != tenant.tenantId || txn.recordedAt.isAfter(refEnd)) {
        continue;
      }
      final period = txn.billingPeriod.isNotEmpty
          ? txn.billingPeriod
          : Formatters.periodKey(txn.recordedAt);
      if (period.compareTo(Formatters.periodKey(refStart)) > 0) continue;
      byPeriod.putIfAbsent(period, () => <LedgerTransaction>[]).add(txn);
    }

    var totalDue = 0.0;
    var totalExpected = 0.0;
    var totalPaid = 0.0;
    final duePeriods = <String>[];
    var cursor = leaseStart;
    while (!cursor.isAfter(refStart)) {
      final period = Formatters.periodKey(cursor);
      final start = Formatters.monthStart(cursor);
      final end = Formatters.monthEnd(cursor);
      var ebRaised = 0.0;
      var paid = 0.0;
      var waived = 0.0;
      for (final txn in (byPeriod[period] ?? const <LedgerTransaction>[])) {
        final recordedInMonth =
            !txn.recordedAt.isBefore(start) && !txn.recordedAt.isAfter(end);
        final matchesBilling =
            txn.billingPeriod.isNotEmpty && txn.billingPeriod == period;
        if (!recordedInMonth && !matchesBilling) continue;
        if (txn.isWaiver) {
          waived += txn.ledgerAmount;
          continue;
        }
        if (txn.type == TransactionType.EB_BILL && txn.isIncome) {
          ebRaised += txn.ledgerAmount;
        }
        if ((txn.type == TransactionType.RENT_PAYMENT ||
                txn.type == TransactionType.MAINTENANCE_FEE ||
                txn.type == TransactionType.EB_BILL) &&
            txn.isIncome) {
          paid += txn.ledgerAmount;
        }
      }

      final expectedEb = fixedEb > 0 ? fixedEb : ebRaised;
      final expectedMonth =
          math.max(0.0, rent + maintenance + expectedEb - waived);
      final monthDue = math.max(0.0, expectedMonth - paid);
      totalExpected += expectedMonth;
      totalPaid += paid;
      if (monthDue > 0.5) {
        totalDue += monthDue;
        duePeriods.add(period);
      }
      cursor = DateTime(cursor.year, cursor.month + 1);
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
      monthlyRent: monthlyRent,
      duePeriods: duePeriods,
      phone: tenant.phone.isEmpty ? null : tenant.phone,
    );
  }
}
