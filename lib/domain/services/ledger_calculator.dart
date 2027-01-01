import 'dart:math' as math;

import '../../core/utils/formatters.dart';
import '../../core/utils/json_utils.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/monthly_ledger.dart';
import '../models/property.dart';
import '../models/report.dart';
import '../models/tenant.dart';
import 'due_calculator.dart';

/// Pure aggregation logic behind the dashboard and the reports screen.
///
/// Kept free of I/O so it can be unit tested with plain Dart objects.
abstract final class LedgerCalculator {
  /// Single pass that produces every KPI the dashboard renders.
  static DashboardMetrics buildDashboard({
    required List<Property> properties,
    required List<Tenant> tenants,
    required List<LedgerTransaction> transactions,
    required DateTime now,
    List<MonthlyLedger> ledgers = const <MonthlyLedger>[],
  }) {
    final visible = properties.where((p) => !p.isArchived).toList();
    final monthStart = Formatters.monthStart(now);
    final monthEnd = Formatters.monthEnd(now);
    final lastMonthStart = DateTime(now.year, now.month - 1);
    final lastMonthEnd = DateTime(now.year, now.month, 0, 23, 59, 59);

    var income = 0.0;
    var expenses = 0.0;
    var recurringIncomeCollected = 0.0;

    for (final txn in transactions) {
      final at = txn.recordedAt;
      if (at.isBefore(monthStart) || at.isAfter(monthEnd)) continue;
      if (txn.isWaiver) continue;
      if (txn.isIncome) {
        income += txn.ledgerAmount;
        if (txn.type == TransactionType.RENT_PAYMENT ||
            txn.type == TransactionType.MAINTENANCE_FEE)
          recurringIncomeCollected += txn.ledgerAmount;
      } else {
        expenses += txn.ledgerAmount;
      }
    }

    var lastMonthIncome = 0.0;
    for (final txn in transactions) {
      if (!txn.isIncome || txn.isWaiver) continue;
      final at = txn.recordedAt;
      if (at.isBefore(lastMonthStart) || at.isAfter(lastMonthEnd)) continue;
      lastMonthIncome += txn.ledgerAmount;
    }

    final activeTenants =
        tenants.where((t) => t.isActive).toList(growable: false);
    final dues = DueCalculator.forActiveTenants(
      properties: visible,
      tenants: activeTenants,
      transactions: transactions,
      month: now,
    );

    final occupied =
        visible.where((p) => p.currentStatus == PropertyStatus.OCCUPIED).length;
    final vacant =
        visible.where((p) => p.currentStatus == PropertyStatus.VACANT).length;
    final maintenance = visible
        .where((p) => p.currentStatus == PropertyStatus.UNDER_MAINTENANCE)
        .length;

    // Calculate expected rent for units with active tenants whose lease has started.
    // This aligns with DueCalculator.forActiveTenants which calculates dues for ALL
    // active tenants regardless of property status, so expectedRentForOccupiedUnits
    // and pendingDues are consistent. Only includes tenants whose lease has started
    // by the reference month.
    var expectedRentForOccupiedUnits = 0.0;
    final refMonthStart = Formatters.monthStart(now);
    for (final tenant in activeTenants) {
      // Check if tenant's lease has started by this month
      final leaseStartMonth = Formatters.monthStart(tenant.leaseStartDate);
      if (leaseStartMonth.isAfter(refMonthStart)) continue;
      
      // Find the property for this tenant
      final property = visible.firstWhere(
        (p) => p.propertyId == tenant.propertyId,
        orElse: () => Property(
          propertyId: tenant.propertyId,
          propertyName: 'Property',
          address: '',
          city: '',
          createdAt: now,
          updatedAt: now,
        ),
      );
      
      // Use tenant's effective rent (considering overrides/revisions) + maintenance
      final hasRevisions = tenant.rentRevisions.isNotEmpty;
      double rent;
      double maintenance;
      
      if (hasRevisions) {
        final baseRent = property.baseRent;
        final baseMaintenance = property.baseMaintenance;
        final rates = tenant.rateFor(
          baseRent: baseRent,
          baseMaintenance: baseMaintenance,
          billingPeriod: Formatters.periodKey(refMonthStart),
        );
        rent = rates.$1;
        maintenance = rates.$2;
      } else {
        rent = tenant.rentFor(property.baseRent);
        maintenance = tenant.maintenanceFor(property.baseMaintenance);
      }
      
      expectedRentForOccupiedUnits += rent + maintenance;
    }
    expectedRentForOccupiedUnits = JsonUtils.money(expectedRentForOccupiedUnits);
    return DashboardMetrics(
      totalProperties: visible.length,
      occupiedCount: occupied,
      vacantCount: vacant,
      maintenanceCount: maintenance,
      activeTenantCount: activeTenants.length,
      incomeThisMonth: JsonUtils.money(income),
      expensesThisMonth: JsonUtils.money(expenses),
      recurringIncomeCollectedThisMonth: JsonUtils.money(recurringIncomeCollected),
      pendingDues: JsonUtils.money(
        dues.fold<double>(0, (sum, d) => sum + d.dueAmount),
      ),
      pendingTenantCount: dues.length,
      lastMonthIncome: JsonUtils.money(lastMonthIncome),
      trend: ledgers.isNotEmpty
          ? trendFromLedgers(ledgers)
          : trendFromTransactions(transactions, now),
      duesByTenant: dues,
      expectedRentForOccupiedUnits: expectedRentForOccupiedUnits,
    );
  }

  /// Expected-vs-paid position for one tenant across every month from the
  /// lease start up to [month] (the reference "now"). Unlike the previous
  /// single-month pass, this surfaces dues carried over from earlier months
  /// (e.g. last month's unpaid rent) instead of only the current month.
  static TenantDue? dueForTenant({
    required Tenant tenant,
    required Property property,
    required List<LedgerTransaction> transactions,
    required DateTime month,
  }) {
    return DueCalculator.forTenant(
      tenant: tenant,
      property: property,
      transactions: transactions,
      month: month,
    );
  }

  /// Builds the immutable bundle consumed by the reports screen + exporters.
  static ReportBundle buildReport({
    required List<LedgerTransaction> transactions,
    required LedgerFilter filter,
    List<Property> properties = const <Property>[],
  }) {
    final matched = transactions.where(filter.matches).toList()
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    final names = <String, String>{
      for (final property in properties)
        property.propertyId: property.propertyName,
    };
    return ReportBundle(
      filter: filter,
      transactions: matched,
      propertyNames: names,
      generatedAt: DateTime.now(),
    );
  }

  /// Rolls the current month into a [MonthlyLedger] shape (client-side
  /// optimistic aggregation; the Cloud Function is the source of truth).
  static MonthlyLedger rollUp({
    required List<Property> properties,
    required List<Tenant> tenants,
    required List<LedgerTransaction> transactions,
    required DateTime month,
  }) {
    final start = Formatters.monthStart(month);
    final period = Formatters.periodKey(start);
    final periodTransactions = _deduplicateTransactions(
      transactions.where((txn) => txn.billingPeriod == period),
    );
    final activeProperties =
        properties.where((property) => !property.isArchived).toList();

    var rent = 0.0;
    var maintenance = 0.0;
    var eb = 0.0;
    var water = 0.0;
    var other = 0.0;
    var expenses = 0.0;
    var count = 0;
    final breakdown = <String, PropertyLedgerSummary>{
      for (final property in activeProperties)
        property.propertyId: PropertyLedgerSummary(
          propertyId: property.propertyId,
          propertyName: property.propertyName,
        ),
    };
    final names = {
      for (final p in activeProperties) p.propertyId: p.propertyName,
    };

    for (final txn in periodTransactions) {
      if (!breakdown.containsKey(txn.propertyId)) continue;
      if (txn.isWaiver) {
        count++;
        continue;
      }
      count++;
      final summary = breakdown.putIfAbsent(
        txn.propertyId,
        () => PropertyLedgerSummary(
          propertyId: txn.propertyId,
          propertyName: names[txn.propertyId] ?? 'Property',
        ),
      );

      var r = summary.rentCollected;
      var m = summary.maintenanceCollected;
      var e = summary.ebCollected;
      var w = summary.waterCollected;
      var o = summary.otherIncome;
      var x = summary.expenses;

      switch (txn.type) {
        case TransactionType.RENT_PAYMENT:
          r += txn.ledgerAmount;
          break;
        case TransactionType.MAINTENANCE_FEE:
          m += txn.ledgerAmount;
          break;
        case TransactionType.EB_BILL:
          e += txn.ledgerAmount;
          break;
        case TransactionType.WATER_BILL:
          w += txn.ledgerAmount;
          break;
        default:
          if (txn.isIncome) {
            o += txn.ledgerAmount;
          } else {
            x += txn.ledgerAmount;
          }
      }

      breakdown[txn.propertyId] = PropertyLedgerSummary(
        propertyId: summary.propertyId,
        propertyName: summary.propertyName,
        rentCollected: r,
        maintenanceCollected: m,
        ebCollected: e,
        waterCollected: w,
        otherIncome: o,
        expenses: x,
        transactionCount: summary.transactionCount + 1,
      );

      switch (txn.type) {
        case TransactionType.RENT_PAYMENT:
          rent += txn.ledgerAmount;
          break;
        case TransactionType.MAINTENANCE_FEE:
          maintenance += txn.ledgerAmount;
          break;
        case TransactionType.EB_BILL:
          eb += txn.ledgerAmount;
          break;
        case TransactionType.WATER_BILL:
          water += txn.ledgerAmount;
          break;
        default:
          if (txn.isIncome) {
            other += txn.ledgerAmount;
          } else {
            expenses += txn.ledgerAmount;
          }
      }
    }

    var pendingDues = 0.0;
    var pendingTenantCount = 0;
    final daysInPeriod = DateTime(start.year, start.month + 1, 0).day;
    for (final tenant in tenants) {
      if (!tenant.isActive) continue;
      final property = activeProperties.cast<Property?>().firstWhere(
            (candidate) => candidate?.propertyId == tenant.propertyId,
            orElse: () => null,
          );
      if (property == null) continue;
      final leaseStart = tenant.leaseStartDate;
      if (leaseStart.isAfter(DateTime(start.year, start.month + 1, 0))) {
        continue;
      }
      final daysOccupied =
          leaseStart.year == start.year && leaseStart.month == start.month
              ? daysInPeriod - leaseStart.day + 1
              : daysInPeriod;
      final expected = (tenant.rentFor(property.baseRent) +
              tenant.maintenanceFor(property.baseMaintenance)) /
          daysInPeriod *
          daysOccupied;
      final collected = periodTransactions
          .where((txn) =>
              txn.tenantId == tenant.tenantId &&
              (txn.type == TransactionType.RENT_PAYMENT ||
                  txn.type == TransactionType.MAINTENANCE_FEE))
          .fold<double>(0, (sum, txn) => sum + txn.ledgerAmount);
      final due = math.max(0, expected - collected);
      if (due > 0.5) {
        pendingDues += due;
        pendingTenantCount++;
      }
    }

    return MonthlyLedger(
      period: period,
      year: start.year,
      month: start.month,
      totalRentCollected: JsonUtils.money(rent),
      totalMaintenanceCollected: JsonUtils.money(maintenance),
      totalEbCollected: JsonUtils.money(eb),
      totalWaterCollected: JsonUtils.money(water),
      totalOtherIncome: JsonUtils.money(other),
      totalExpensesIncurred: JsonUtils.money(expenses),
      pendingDues: JsonUtils.money(pendingDues),
      pendingTenantCount: pendingTenantCount,
      propertyBreakdown: breakdown,
      transactionCount: count,
      updatedAt: DateTime.now(),
    );
  }

  static List<TrendPoint> trendFromLedgers(List<MonthlyLedger> ledgers) {
    final sorted = [...ledgers]..sort((a, b) => a.period.compareTo(b.period));
    return sorted
        .map(
          (l) => TrendPoint(
            period: l.period,
            income: l.totalIncome,
            expenses: l.totalExpensesIncurred,
          ),
        )
        .toList(growable: false);
  }

  /// Fallback trend built from raw transactions (used before the monthly
  /// ledger documents exist).
  static List<TrendPoint> trendFromTransactions(
    List<LedgerTransaction> transactions,
    DateTime now, {
    int months = 6,
  }) {
    final points = <TrendPoint>[];
    for (var i = months - 1; i >= 0; i--) {
      final ref = DateTime(now.year, now.month - i);
      final start = Formatters.monthStart(ref);
      final end = Formatters.monthEnd(ref);
      var income = 0.0;
      var expense = 0.0;
      for (final txn in transactions) {
        final at = txn.recordedAt;
        if (at.isBefore(start) || at.isAfter(end)) continue;
        if (txn.isWaiver) continue;
        if (txn.isIncome) {
          income += txn.ledgerAmount;
        } else {
          expense += txn.ledgerAmount;
        }
      }
      points.add(TrendPoint(
        period: Formatters.periodKey(ref),
        income: JsonUtils.money(income),
        expenses: JsonUtils.money(expense),
      ));
    }
    return points;
  }

  static List<MonthlyLedger> buildMonthlyLedgers({
    required List<Property> properties,
    required List<Tenant> tenants,
    required List<LedgerTransaction> transactions,
    required DateTime now,
    int months = 12,
  }) {
    final activeProperties = properties.where((p) => !p.isArchived).toList();
    final monthEnd = Formatters.monthEnd(now);
    final activeTenants = tenants.where((t) => t.isActive).toList();
    final archivedIds = properties
        .where((p) => p.isArchived)
        .map((p) => p.propertyId)
        .toSet();

    final uniqueTransactions = _deduplicateTransactions(transactions);

    final ledgers = <MonthlyLedger>[];
    for (var i = months - 1; i >= 0; i--) {
      final ref = DateTime(now.year, now.month - i);
      final start = Formatters.monthStart(ref);
      final end = Formatters.monthEnd(ref);
      final period = Formatters.periodKey(ref);
      if (start.isAfter(monthEnd)) continue;

      final periodTransactions = uniqueTransactions.where((txn) {
        final at = txn.recordedAt;
        return !at.isBefore(start) && !at.isAfter(end);
      }).toList(growable: false);

      var rent = 0.0;
      var maintenance = 0.0;
      var eb = 0.0;
      var water = 0.0;
      var other = 0.0;
      var expenses = 0.0;
      var count = 0;
      final breakdown = <String, PropertyLedgerSummary>{
        for (final property in activeProperties)
          property.propertyId: PropertyLedgerSummary(
            propertyId: property.propertyId,
            propertyName: property.propertyName,
          ),
      };
      final names = {
        for (final p in activeProperties) p.propertyId: p.propertyName,
      };

      for (final txn in periodTransactions) {
        if (!breakdown.containsKey(txn.propertyId)) continue;
        if (txn.isWaiver) {
          count++;
          continue;
        }
        count++;
        final summary = breakdown.putIfAbsent(
          txn.propertyId,
          () => PropertyLedgerSummary(
            propertyId: txn.propertyId,
            propertyName: names[txn.propertyId] ?? 'Property',
          ),
        );

        var r = summary.rentCollected;
        var m = summary.maintenanceCollected;
        var e = summary.ebCollected;
        var w = summary.waterCollected;
        var o = summary.otherIncome;
        var x = summary.expenses;

        switch (txn.type) {
          case TransactionType.RENT_PAYMENT:
            r += txn.ledgerAmount;
            break;
          case TransactionType.MAINTENANCE_FEE:
            m += txn.ledgerAmount;
            break;
          case TransactionType.EB_BILL:
            e += txn.ledgerAmount;
            break;
          case TransactionType.WATER_BILL:
            w += txn.ledgerAmount;
            break;
          default:
            if (txn.isIncome) {
              o += txn.ledgerAmount;
            } else {
              x += txn.ledgerAmount;
            }
        }

        breakdown[txn.propertyId] = PropertyLedgerSummary(
          propertyId: summary.propertyId,
          propertyName: summary.propertyName,
          rentCollected: r,
          maintenanceCollected: m,
          ebCollected: e,
          waterCollected: w,
          otherIncome: o,
          expenses: x,
          transactionCount: summary.transactionCount + 1,
        );

        switch (txn.type) {
          case TransactionType.RENT_PAYMENT:
            rent += txn.ledgerAmount;
            break;
          case TransactionType.MAINTENANCE_FEE:
            maintenance += txn.ledgerAmount;
            break;
          case TransactionType.EB_BILL:
            eb += txn.ledgerAmount;
            break;
          case TransactionType.WATER_BILL:
            water += txn.ledgerAmount;
            break;
          default:
            if (txn.isIncome) {
              other += txn.ledgerAmount;
            } else {
              expenses += txn.ledgerAmount;
            }
        }
      }

      var pendingDues = 0.0;
      var pendingTenantCount = 0;
      final daysInPeriod = DateTime(start.year, start.month + 1, 0).day;
      for (final tenant in tenants) {
        if (!tenant.isActive) continue;
        final property = activeProperties.cast<Property?>().firstWhere(
              (candidate) => candidate?.propertyId == tenant.propertyId,
              orElse: () => null,
            );
        if (property == null) continue;
        final leaseStart = tenant.leaseStartDate;
        if (leaseStart.isAfter(DateTime(start.year, start.month + 1, 0))) {
          continue;
        }
        final daysOccupied =
            leaseStart.year == start.year && leaseStart.month == start.month
                ? daysInPeriod - leaseStart.day + 1
                : daysInPeriod;
        final expected = (tenant.rentFor(property.baseRent) +
                tenant.maintenanceFor(property.baseMaintenance)) /
            daysInPeriod *
            daysOccupied;
        final collected = periodTransactions
            .where((txn) =>
                txn.tenantId == tenant.tenantId &&
                (txn.type == TransactionType.RENT_PAYMENT ||
                    txn.type == TransactionType.MAINTENANCE_FEE))
            .fold<double>(0, (sum, txn) => sum + txn.ledgerAmount);
        final due = math.max(0, expected - collected);
        if (due > 0.5) {
          pendingDues += due;
          pendingTenantCount++;
        }
      }

      ledgers.add(MonthlyLedger(
        period: period,
        year: start.year,
        month: start.month,
        totalRentCollected: JsonUtils.money(rent),
        totalMaintenanceCollected: JsonUtils.money(maintenance),
        totalEbCollected: JsonUtils.money(eb),
        totalWaterCollected: JsonUtils.money(water),
        totalOtherIncome: JsonUtils.money(other),
        totalExpensesIncurred: JsonUtils.money(expenses),
        pendingDues: JsonUtils.money(pendingDues),
        pendingTenantCount: pendingTenantCount,
        propertyBreakdown: breakdown,
        transactionCount: count,
        updatedAt: DateTime.now(),
      ));
    }
    return ledgers;
  }

  static List<LedgerTransaction> _deduplicateTransactions(
    Iterable<LedgerTransaction> transactions,
  ) {
    final unique = <String, LedgerTransaction>{};
    var index = 0;
    for (final txn in transactions) {
      final key = txn.transactionId.isNotEmpty
          ? '${txn.propertyId}:${txn.transactionId}'
          : '${txn.propertyId}-$index';
      unique[key] = txn;
      index++;
    }
    return unique.values.toList(growable: false);
  }
}
