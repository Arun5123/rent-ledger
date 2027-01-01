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
      final maintenancePayment = LedgerTransaction(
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
        transactions: [rentPayment, maintenancePayment],
        month: now,
      );

      expect(due, isNull);
    });

    test('late payment applied to oldest month clears previous month', () {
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

      // Payment of 16000 in October for September
      final payment = LedgerTransaction(
        transactionId: 'tx_1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 16000,
        billingPeriod: '2026-09',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: tenantWithDues,
        property: property,
        transactions: [payment],
        month: now,
      );

      // September should be cleared (oldest), October has 16000 remaining
      expect(due, isNotNull);
      expect(due!.expectedAmount, 32000.0);
      expect(due.paidAmount, 16000.0);
      expect(due.dueAmount, 16000.0);
      expect(due.duePeriods, <String>['2026-10']);
    });

    test('clears a past month when billing period matches unpaid month', () {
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

      // Payment of 16000 with September billing period
      final payment = LedgerTransaction(
        transactionId: 'tx_1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 16000,
        billingPeriod: '2026-09',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: tenantWithDues,
        property: property,
        transactions: [payment],
        month: now,
      );

      // September should be cleared, October has 16000 remaining
      expect(due, isNotNull);
      expect(due!.dueAmount, 16000.0);
      expect(due.duePeriods, <String>['2026-10']);
    });

    test('aggregates dues across all unpaid months', () {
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

      // Small partial payment of 5000
      final payment = LedgerTransaction(
        transactionId: 'tx_1',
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

      final due = LedgerCalculator.dueForTenant(
        tenant: tenantWithDues,
        property: property,
        transactions: [payment],
        month: now,
      );

      // Both months still have dues: Sept 16000, Oct 11000 = 27000 total
      expect(due, isNotNull);
      expect(due!.expectedAmount, 32000.0);
      expect(due.paidAmount, 5000.0);
      expect(due.dueAmount, 27000.0);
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
      final overpayment = LedgerTransaction(
        transactionId: 'tx1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 20000,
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

      expect(due, isNull);
    });

    test('late payment after due date still counts as on-time if within month', () {
      // Payment on 28th for current month
      final payment = LedgerTransaction(
        transactionId: 'tx1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 16000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 28),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [payment],
        month: now,
      );

      expect(due, isNull);
    });

    test('partial payment leaves pending due', () {
      final payment = LedgerTransaction(
        transactionId: 'tx1',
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
        transactions: [payment],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.expectedAmount, 16000.0);
      expect(due.paidAmount, 8000.0);
      expect(due.dueAmount, 8000.0);
    });

    test('multiple partial payments aggregate correctly', () {
      final payment1 = LedgerTransaction(
        transactionId: 'tx1',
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
      final payment2 = LedgerTransaction(
        transactionId: 'tx2',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 6000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 15),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: activeTenant,
        property: property,
        transactions: [payment1, payment2],
        month: now,
      );

      expect(due, isNotNull);
      expect(due!.expectedAmount, 16000.0);
      expect(due.paidAmount, 11000.0);
      expect(due.dueAmount, 5000.0);
    });

    test('exited tenant has no dues in active dashboard', () {
      final exitedTenant = Tenant(
        tenantId: 't_exited',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Exited Tenant',
        phone: '9876543212',
        leaseStartDate: DateTime(2026, 10, 1),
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
      // Tenant owes September (16000), October (16000)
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

      // Payment of 20000 - clears September (16000), 4000 toward October
      final payment = LedgerTransaction(
        transactionId: 'tx_1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 20000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 10),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: tenantWithDues,
        property: property,
        transactions: [payment],
        month: now,
      );

      // September cleared, October has 12000 remaining
      expect(due, isNotNull);
      expect(due!.dueAmount, 12000.0);
      expect(due.duePeriods, <String>['2026-10']);
    });

    test('payment exceeding single period clears oldest first', () {
      // Tenant owes September (16000), October (16000)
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

      // Payment of 32000 - clears both months completely
      final payment = LedgerTransaction(
        transactionId: 'tx_1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 32000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 10),
        createdBy: 'u1',
        createdAt: now,
      );

      final due = LedgerCalculator.dueForTenant(
        tenant: tenantWithDues,
        property: property,
        transactions: [payment],
        month: now,
      );

      // Both months cleared, no dues
      expect(due, isNull);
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

  group('LedgerCalculator collectionEfficiency', () {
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

    test('collectionEfficiency is 0 when no payments collected', () {
      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [activeTenant],
        transactions: const [],
        now: now,
      );

      expect(dashboard.collectionEfficiency, 0.0);
      expect(dashboard.expectedRentForOccupiedUnits, 16000.0);
      expect(dashboard.recurringIncomeCollectedThisMonth, 0.0);
    });

    test('collectionEfficiency is 100% when full rent + maintenance collected', () {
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
      final maintenancePayment = LedgerTransaction(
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

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [activeTenant],
        transactions: [rentPayment, maintenancePayment],
        now: now,
      );

      expect(dashboard.collectionEfficiency, 100.0);
      expect(dashboard.expectedRentForOccupiedUnits, 16000.0);
      expect(dashboard.recurringIncomeCollectedThisMonth, 16000.0);
    });

    test('collectionEfficiency is 50% when half collected', () {
      final rentPayment = LedgerTransaction(
        transactionId: 'tx1',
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

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [activeTenant],
        transactions: [rentPayment],
        now: now,
      );

      expect(dashboard.collectionEfficiency, 50.0);
      expect(dashboard.expectedRentForOccupiedUnits, 16000.0);
      expect(dashboard.recurringIncomeCollectedThisMonth, 8000.0);
    });

    test('collectionEfficiency excludes water bill from recurring income', () {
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

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property],
        tenants: [activeTenant],
        transactions: [waterPayment],
        now: now,
      );

      // Water bill should not count toward recurring income collected
      expect(dashboard.recurringIncomeCollectedThisMonth, 0.0);
      expect(dashboard.collectionEfficiency, 0.0);
    });

    test('collectionEfficiency with multiple properties and tenants', () {
      final property2 = Property(
        propertyId: 'p2',
        propertyName: 'Flat 102',
        address: '456 Main St',
        city: 'Chennai',
        currentStatus: PropertyStatus.OCCUPIED,
        baseRent: 20000,
        baseMaintenance: 2000,
        createdAt: now,
        updatedAt: now,
      );

      final activeTenant2 = Tenant(
        tenantId: 't2',
        propertyId: 'p2',
        ownerId: 'u1',
        name: 'Jane Smith',
        phone: '9876543211',
        leaseStartDate: DateTime(2026, 10, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      // Full payment for property 1 (16000)
      final rentPayment1 = LedgerTransaction(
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
      final maintenancePayment1 = LedgerTransaction(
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

      // Partial payment for property 2 (10000 out of 22000)
      final rentPayment2 = LedgerTransaction(
        transactionId: 'tx3',
        propertyId: 'p2',
        ownerId: 'u1',
        tenantId: 't2',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 10000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'u1',
        createdAt: now,
      );

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [property, property2],
        tenants: [activeTenant, activeTenant2],
        transactions: [rentPayment1, maintenancePayment1, rentPayment2],
        now: now,
      );

      // Expected: 16000 + 22000 = 38000
      // Collected: 16000 + 10000 = 26000
      // Efficiency: 26000 / 38000 * 100 = 68.42%
      expect(dashboard.expectedRentForOccupiedUnits, 38000.0);
      expect(dashboard.recurringIncomeCollectedThisMonth, 26000.0);
      expect(dashboard.collectionEfficiency, closeTo(68.42, 0.01));
    });

    test('collectionEfficiency is 0 when expected rent is 0 (no occupied units)', () {
      final vacantProperty = Property(
        propertyId: 'p_vacant',
        propertyName: 'Vacant Flat',
        address: '789 Main St',
        city: 'Chennai',
        currentStatus: PropertyStatus.VACANT,
        baseRent: 15000,
        baseMaintenance: 1000,
        createdAt: now,
        updatedAt: now,
      );

      final dashboard = LedgerCalculator.buildDashboard(
        properties: [vacantProperty],
        tenants: const [],
        transactions: const [],
        now: now,
      );

      expect(dashboard.expectedRentForOccupiedUnits, 0.0);
      expect(dashboard.collectionEfficiency, 0.0);
    });
  });
}
