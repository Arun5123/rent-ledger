import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/services/due_calculator.dart';
import 'package:rentledger/domain/services/ledger_calculator.dart';

void main() {
  group('LedgerCalculator dues calculation', () {
    final now = DateTime(2026, 10, 15);
    final property = Property(
      propertyId: 'p1',
      propertyName: 'Flat 101',
      address: '123 Main St',
      city: 'Chennai',
      currentStatus: PropertyStatus.OCCUPIED,
      baseRent: 15000,
      baseMaintenance: 1000,
      createdAt: now,
      updatedAt: now,
    );

    final activeTenant = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: 'u1',
      name: 'John Doe',
      phone: '9876543210',
      leaseStartDate: DateTime(2026, 10, 1),
      status: TenantStatus.ACTIVE,
      createdAt: now,
      updatedAt: now,
    );

    test('calculates correct due when no payments recorded', () {
      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: const [],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.expectedAmount, 16000.0);
      expect(due.paidAmount, 0.0);
      expect(due.dueAmount, 16000.0);

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [activeTenant],
        transactions: const [],
        now: now,
      );

      expect(dashboard.pendingDues, 16000.0);
      expect(dashboard.pendingTenantCount, 1);
      expect(dashboard.duesByTenant.length, 1);
      expect(dashboard.duesByTenant.first.tenantName, 'John Doe');
    });

    test('shared due service returns sorted dues for active tenants', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [property],
        tenants: [activeTenant],
        transactions: const [],
        month: now,
      );

      expect(dues, hasLength(1));
      expect(dues.first.tenantId, 't1');
      expect(dues.first.dueAmount, 16000.0);
    });

    test('shared due service excludes tenants on archived properties', () {
      final archivedProperty = Property(
        propertyId: property.propertyId,
        propertyName: property.propertyName,
        address: property.address,
        city: property.city,
        baseRent: property.baseRent,
        baseMaintenance: property.baseMaintenance,
        isArchived: true,
        createdAt: property.createdAt,
        updatedAt: property.updatedAt,
      );

      final dues = DueCalculator.forActiveTenants(
        properties: [archivedProperty],
        tenants: [activeTenant],
        transactions: const [],
        month: now,
      );

      expect(dues, isEmpty);
    });

    test('deducts payments matching billing period or current month', () {
      final payment = LedgerTransaction(
        transactionId: 'tx1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 10000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [payment],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.expectedAmount, 16000.0);
      expect(due.paidAmount, 10000.0);
      expect(due.dueAmount, 6000.0);
    });

    test('does not let water payments offset rent or maintenance dues', () {
      final waterPayment = LedgerTransaction(
        transactionId: 'water-1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.WATER_BILL,
        category: TransactionCategory.INCOME,
        amount: 500,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [waterPayment],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.expectedAmount, 16000.0);
      expect(due.paidAmount, 0.0);
      expect(due.dueAmount, 16000.0);
    });

    test('returns null when fully paid (nothing pending)', () {
      final rentPayment = LedgerTransaction(
        transactionId: 'tx1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );
      final maintPayment = LedgerTransaction(
        transactionId: 'tx2',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.MAINTENANCE_FEE,
        category: TransactionCategory.INCOME,
        amount: 1000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [rentPayment, maintPayment],
        month: now,
      );

      // Fully paid months produce no pending due.
      expect(due, isNull);

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [activeTenant],
        transactions: [rentPayment, maintPayment],
        now: now,
      );

      expect(dashboard.pendingDues, 0.0);
      expect(dashboard.pendingTenantCount, 0);
      expect(dashboard.duesByTenant.isEmpty, isTrue);
    });

    test('late payment applied to oldest month clears previous month', () {
      // Lease started in September; reference date is mid-October.
      final lateTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'John Doe',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 9, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      // Tenant pays 16000 with October billing period.
      // With oldest-first allocation, this clears September, leaving October pending.
      final payment = LedgerTransaction(
        transactionId: 'tx_oct',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 16000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: lateTenant,
        property: property,
        transactions: [payment],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.dueAmount, 16000.0);
      expect(due.monthlyRent, 16000.0);
      expect(due.expectedAmount, 32000.0);
      expect(due.paidAmount, 16000.0);
      // September cleared, October pending (oldest-first allocation)
      expect(due.duePeriods, <String>['2026-10']);

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [lateTenant],
        transactions: [payment],
        now: now,
      );

      expect(dashboard.pendingDues, 16000.0);
      expect(dashboard.pendingTenantCount, 1);
      expect(dashboard.duesByTenant.length, 1);
    });

    test('clears a past month when billing period matches unpaid month', () {
      final overdueTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'John Doe',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 9, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      // September's rent is paid in October with September's billing period.
      final sepPayment = LedgerTransaction(
        transactionId: 'tx_sep',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 16000,
        billingPeriod: '2026-09',
        recordedAt: DateTime(2026, 10, 10),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: overdueTenant,
        property: property,
        transactions: [sepPayment],
        month: now,
      );

      expect(due, isNotNull);
      // September cleared; October still pending.
      expect(due!.dueAmount, 16000.0);
      expect(due.expectedAmount, 32000.0);
      expect(due.paidAmount, 16000.0);
      expect(due.duePeriods, <String>['2026-10']);
    });

    test('aggregates dues across all unpaid months', () {
      final neverPaid = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Never Paid',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 9, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: neverPaid,
        property: property,
        transactions: const [],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.dueAmount, 32000.0);
      expect(due.expectedAmount, 32000.0);
      expect(due.paidAmount, 0.0);
      expect(due.monthlyRent, 16000.0);
      expect(due.duePeriods, <String>['2026-09', '2026-10']);
    });

    test('future lease tenant has no dues for current month', () {
      final futureTenant = Tenant(
        tenantId: 't2',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Future Tenant',
        phone: '9876543211',
        leaseStartDate: DateTime(2026, 11, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: futureTenant,
        property: property,
        transactions: const [],
        month: now,
      );

      expect(due, isNull);
    });


    test('overpayment creates credit with no pending dues', () {
      // Tenant pays 20000 (rent + maintenance = 16000 expected), 4000 overpaid
      final overpayment = LedgerTransaction(
        transactionId: 'tx_overpay',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 20000, // Exceeds expected 16000
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [overpayment],
        month: now,
      );

      // No pending due - payment exceeded expected amount
      expect(due, isNull);

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [activeTenant],
        transactions: [overpayment],
        now: now,
      );

      expect(dashboard.pendingDues, 0.0);
      expect(dashboard.pendingTenantCount, 0);
    });

    test('late payment after due date still counts as on-time if within month', () {
      // Due date is October 1st (15000 rent + 1000 maintenance = 16000)
      // Tenant pays on October 15th (after due date but within current month)
      final latePayment = LedgerTransaction(
        transactionId: 'tx_late',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 16000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 15), // 15 days late
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [latePayment],
        month: now,
      );

      // Payment within billing period counts as on-time
      expect(due, isNull);
    });

    test('partial payment leaves pending due', () {
      // Tenant pays only 8000 instead of 16000
      final partialPayment = LedgerTransaction(
        transactionId: 'tx_partial',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 8000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [partialPayment],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.expectedAmount, 16000.0);
      expect(due.paidAmount, 8000.0);
      expect(due.dueAmount, 8000.0);
    });

    test('multiple partial payments aggregate correctly', () {
      // Tenant makes two partial payments totaling 16000
      final partial1 = LedgerTransaction(
        transactionId: 'tx_partial1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 5000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final partial2 = LedgerTransaction(
        transactionId: 'tx_partial2',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 11000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 20),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [partial1, partial2],
        month: now,
      );

      // Combined payments cover full amount
      expect(due, isNull);
    });

    test('exited tenant has no dues in active dashboard', () {
      final exitedTenant = Tenant(
        tenantId: 't3',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Exited Tenant',
        phone: '9876543212',
        leaseStartDate: DateTime(2026, 1, 1),
        leaseEndDate: DateTime(2026, 9, 30),
        status: TenantStatus.EXITED,
        createdAt: now,
        updatedAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: exitedTenant,
        property: property,
        transactions: const [],
        month: now,
      );

      expect(due, isNull);
    });

    test('late payment covering multiple months clears oldest first', () {
      // Tenant has 2 months of dues (September and October), each 16000.
      final lateTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'John Doe',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 9, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      // Tenant pays 32000 (2 months) in October, all as one payment
      // with October billing period. This should clear both months.
      final earlyPayment = LedgerTransaction(
        transactionId: 'tx_early',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 32000, // Covers 2 months
        billingPeriod: '2026-10', // Late payment - should still go to September first
        recordedAt: DateTime(2026, 10, 20),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: lateTenant,
        property: property,
        transactions: [earlyPayment],
        month: now,
      );

      // Payment of 32000 should clear both months
      expect(due, isNull);
    });

    test('payment exceeding single period clears oldest first', () {
      // Tenant owes September (16000) and October (16000)
      final tenantWithDues = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Jane Doe',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 9, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      // 20000 payment - should clear September (16000) + 4000 of October
      final partialCoverPayment = LedgerTransaction(
        transactionId: 'tx_partial_cover',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 20000, // More than one month
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 15),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: tenantWithDues,
        property: property,
        transactions: [partialCoverPayment],
        month: now,
      );

      expect(due, isNotNull);
      // Total expected 32000, paid 20000, due 12000
      expect(due!.dueAmount, 12000.0);
      // September should be cleared (oldest), October has 12000 remaining
      expect(due.duePeriods, <String>['2026-10']);
    });

    test('multiple payments clear months in oldest-first order', () {
      // Tenant owes September (16000) and October (16000)
      final tenantWithDues = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Bob Smith',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 9, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      // Two payments: first 10000, second 22000 = 32000 total
      final firstPayment = LedgerTransaction(
        transactionId: 'tx_1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 10000,
        billingPeriod: '2026-09',
        recordedAt: DateTime(2026, 9, 25),
        createdBy: 'u1',
        createdAt: now,
      );

      final secondPayment = LedgerTransaction(
        transactionId: 'tx_2',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 22000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 10),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: tenantWithDues,
        property: property,
        transactions: [firstPayment, secondPayment],
        month: now,
      );

      // Both payments should clear both months
      expect(due, isNull);
    });

    test('buildDashboard excludes archived properties from totals', () {
      final archivedProperty = Property(
        propertyId: 'p_archived',
        propertyName: 'Archived Flat',
        address: '100 Old St',
        city: 'Mumbai',
        currentStatus: PropertyStatus.VACANT,
        baseRent: 20000,
        baseMaintenance: 1500,
        isArchived: true,
        createdAt: DateTime(2025, 1, 1),
        updatedAt: DateTime(2025, 6, 1),
      );

      final activeProperty = Property(
        propertyId: 'p1',  // Match activeTenant's propertyId
        propertyName: 'Active Flat',
        address: '200 New St',
        city: 'Chennai',
        currentStatus: PropertyStatus.OCCUPIED,
        baseRent: 15000,
        baseMaintenance: 1000,
        createdAt: now,
        updatedAt: now,
      );

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [activeProperty, archivedProperty],
        tenants: [activeTenant],
        transactions: const [],
        now: now,
      );

      // Archived property should not be counted
      expect(dashboard.totalProperties, 1);
      expect(dashboard.occupiedCount, 1);
      expect(dashboard.vacantCount, 0);
      expect(dashboard.maintenanceCount, 0);
    });

    test('buildDashboard pending dues excludes tenants on archived properties', () {
      final activeProperty = Property(
        propertyId: 'p_active',
        propertyName: 'Active Flat',
        address: '200 New St',
        city: 'Chennai',
        currentStatus: PropertyStatus.OCCUPIED,
        baseRent: 15000,
        baseMaintenance: 1000,
        createdAt: now,
        updatedAt: now,
      );

      final archivedProperty = Property(
        propertyId: 'p_archived2',
        propertyName: 'Archived House',
        address: '300 Old St',
        city: 'Bangalore',
        currentStatus: PropertyStatus.OCCUPIED,
        baseRent: 25000,
        baseMaintenance: 2000,
        isArchived: true,
        createdAt: DateTime(2025, 3, 1),
        updatedAt: DateTime(2025, 7, 1),
      );

      // Tenant on active property
      final tenantOnActive = Tenant(
        tenantId: 't_active',
        propertyId: 'p_active',
        ownerId: 'u1',
        name: 'Active Tenant',
        phone: '9876543212',
        leaseStartDate: DateTime(2026, 10, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      // Tenant on archived property - should be excluded from dues
      final tenantOnArchived = Tenant(
        tenantId: 't_archived',
        propertyId: 'p_archived2',
        ownerId: 'u1',
        name: 'Archived Tenant',
        phone: '9876543211',
        leaseStartDate: DateTime(2025, 4, 1),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime(2025, 4, 1),
        updatedAt: DateTime(2025, 4, 1),
      );

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [activeProperty, archivedProperty],
        tenants: [tenantOnActive, tenantOnArchived],
        transactions: const [],
        now: now,
      );

      // Only tenant on non-archived property should have dues
      expect(dashboard.pendingDues, 16000.0);
      expect(dashboard.pendingTenantCount, 1);
      expect(dashboard.activeTenantCount, 2);
    });

  });
}
