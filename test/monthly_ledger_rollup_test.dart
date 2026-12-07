import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/services/ledger_calculator.dart';

void main() {
  group('Monthly Ledger Rollup', () {
    final now = DateTime(2026, 10, 15);

    late Property property1;
    late Property property2;
    late LedgerTransaction rentPayment;
    late LedgerTransaction maintenanceFee;
    late LedgerTransaction ebBill;
    late LedgerTransaction waterBill;
    late LedgerTransaction expense;
    late LedgerTransaction waiver;
    late LedgerTransaction advanceRefund;

    setUpAll(() {
      property1 = Property(
        propertyId: 'prop-001',
        propertyName: 'Flat 101',
        address: '123 Main St',
        city: 'Mumbai',
        baseRent: 15000,
        baseMaintenance: 1000,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      property2 = Property(
        propertyId: 'prop-002',
        propertyName: 'Flat 102',
        address: '124 Main St',
        city: 'Mumbai',
        baseRent: 12000,
        baseMaintenance: 800,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      rentPayment = LedgerTransaction(
        transactionId: 'rent-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        tenantId: 'tenant-001',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 5),
      );

      maintenanceFee = LedgerTransaction(
        transactionId: 'maint-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        tenantId: 'tenant-001',
        type: TransactionType.MAINTENANCE_FEE,
        category: TransactionCategory.INCOME,
        amount: 1000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 5),
      );

      ebBill = LedgerTransaction(
        transactionId: 'eb-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        tenantId: 'tenant-001',
        type: TransactionType.EB_BILL,
        category: TransactionCategory.INCOME,
        amount: 850,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 5),
      );

      waterBill = ebBill.copyWith(
        type: TransactionType.WATER_BILL,
        amount: 300,
      );

      expense = LedgerTransaction(
        transactionId: 'exp-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        type: TransactionType.PROPERTY_EXPENSE,
        category: TransactionCategory.EXPENSE,
        amount: 2500,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 15),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 15),
      );

      waiver = LedgerTransaction(
        transactionId: 'waiver-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        type: TransactionType.WAIVER,
        category: TransactionCategory.INCOME,
        amount: 500,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 20),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 20),
      );

      advanceRefund = LedgerTransaction(
        transactionId: 'refund-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        type: TransactionType.ADVANCE_REFUND,
        category: TransactionCategory.EXPENSE,
        amount: 5000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 20),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 20),
      );
    });

    test('rollup calculates correct totals for single property', () {
      final transactions = <LedgerTransaction>[
        rentPayment,
        maintenanceFee,
        ebBill,
        expense
      ];
      final properties = [property1];
      final tenants = [
        Tenant(
          tenantId: 'tenant-001',
          propertyId: 'prop-001',
          ownerId: 'user-001',
          name: 'Test Tenant',
          phone: '9876543210',
          leaseStartDate: DateTime(2026, 10, 1),
          status: TenantStatus.ACTIVE,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      ];

      final ledger = LedgerCalculator.rollUp(
        properties: properties,
        tenants: tenants,
        transactions: transactions,
        month: now,
      );

      expect(ledger.period, '2026-10');
      expect(ledger.year, 2026);
      expect(ledger.month, 10);
      expect(ledger.totalRentCollected, 15000.0);
      expect(ledger.totalMaintenanceCollected, 1000.0);
      expect(ledger.totalEbCollected, 850.0);
      expect(ledger.totalExpensesIncurred, 2500.0);
      expect(ledger.transactionCount, 4);
    });

    test('rollup handles multiple properties correctly', () {
      final transaction2 = LedgerTransaction(
        transactionId: 'rent-002',
        propertyId: 'prop-002',
        ownerId: 'user-001',
        tenantId: 'tenant-002',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 12000,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 5),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 5),
      );

      final transactions = <LedgerTransaction>[
        rentPayment,
        maintenanceFee,
        ebBill,
        expense,
        transaction2
      ];
      final properties = [property1, property2];
      final tenants = [
        Tenant(
          tenantId: 'tenant-001',
          propertyId: 'prop-001',
          ownerId: 'user-001',
          name: 'Tenant 1',
          phone: '9876543210',
          leaseStartDate: DateTime(2026, 10, 1),
          status: TenantStatus.ACTIVE,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
        Tenant(
          tenantId: 'tenant-002',
          propertyId: 'prop-002',
          ownerId: 'user-001',
          name: 'Tenant 2',
          phone: '9876543211',
          leaseStartDate: DateTime(2026, 10, 1),
          status: TenantStatus.ACTIVE,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      ];

      final ledger = LedgerCalculator.rollUp(
        properties: properties,
        tenants: tenants,
        transactions: transactions,
        month: now,
      );

      expect(ledger.totalRentCollected, 27000.0); // 15000 + 12000
      expect(ledger.propertyBreakdown.length, 2);
      expect(ledger.propertyBreakdown['prop-001']!.rentCollected, 15000.0);
      expect(ledger.propertyBreakdown['prop-002']!.rentCollected, 12000.0);
    });

    test('rollup counts waivers but not their amounts', () {
      final transactions = <LedgerTransaction>[
        rentPayment,
        maintenanceFee,
        ebBill,
        expense,
        waiver,
      ];
      final properties = [property1];
      final tenants = [
        Tenant(
          tenantId: 'tenant-001',
          propertyId: 'prop-001',
          ownerId: 'user-001',
          name: 'Test Tenant',
          phone: '9876543210',
          leaseStartDate: DateTime(2026, 10, 1),
          status: TenantStatus.ACTIVE,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      ];

      final ledger = LedgerCalculator.rollUp(
        properties: properties,
        tenants: tenants,
        transactions: transactions,
        month: now,
      );

      // Waiver adds to count but not to amounts
      expect(ledger.transactionCount, 5);
      expect(ledger.totalRentCollected, 15000.0); // unchanged
    });

    test('rollup handles advance refund as expense', () {
      final transactions = <LedgerTransaction>[
        rentPayment,
        maintenanceFee,
        ebBill,
        expense,
        advanceRefund,
      ];
      final properties = [property1];
      final tenants = [
        Tenant(
          tenantId: 'tenant-001',
          propertyId: 'prop-001',
          ownerId: 'user-001',
          name: 'Test Tenant',
          phone: '9876543210',
          leaseStartDate: DateTime(2026, 10, 1),
          status: TenantStatus.ACTIVE,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      ];

      final ledger = LedgerCalculator.rollUp(
        properties: properties,
        tenants: tenants,
        transactions: transactions,
        month: now,
      );

      expect(ledger.totalExpensesIncurred, 7500.0); // 2500 + 5000
    });

    test('rollup calculates pending dues from dashboard metrics', () {
      // Tenant with no payments
      final transactions = <LedgerTransaction>[];
      final properties = [property1];
      final tenants = [
        Tenant(
          tenantId: 'tenant-001',
          propertyId: 'prop-001',
          ownerId: 'user-001',
          name: 'Test Tenant',
          phone: '9876543210',
          leaseStartDate: DateTime(2026, 10, 1),
          status: TenantStatus.ACTIVE,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      ];

      final ledger = LedgerCalculator.rollUp(
        properties: properties,
        tenants: tenants,
        transactions: transactions,
        month: now,
      );

      expect(ledger.pendingDues, 16000.0); // 15000 + 1000 rent + maint
      expect(ledger.pendingTenantCount, 1);
    });

    test('rollup handles other income types', () {
      final otherIncome = LedgerTransaction(
        transactionId: 'other-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        type: TransactionType.OTHER,
        category: TransactionCategory.INCOME,
        amount: 1500,
        billingPeriod: '2026-10',
        recordedAt: DateTime(2026, 10, 10),
        createdBy: 'user-001',
        createdAt: DateTime(2026, 10, 10),
      );

      final transactions = <LedgerTransaction>[rentPayment, otherIncome];
      final properties = [property1];
      final tenants = [
        Tenant(
          tenantId: 'tenant-001',
          propertyId: 'prop-001',
          ownerId: 'user-001',
          name: 'Test Tenant',
          phone: '9876543210',
          leaseStartDate: DateTime(2026, 10, 1),
          status: TenantStatus.ACTIVE,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      ];

      final ledger = LedgerCalculator.rollUp(
        properties: properties,
        tenants: tenants,
        transactions: transactions,
        month: now,
      );

      expect(ledger.totalRentCollected, 15000.0);
      expect(ledger.totalOtherIncome, 1500.0);
    });

    test('rollup uses billing period and excludes archived properties', () {
      final archived = property2.copyWith(isArchived: true);
      final lateRecordedPayment = rentPayment.copyWith(
        billingPeriod: '2026-09',
        recordedAt: DateTime(2026, 10, 10),
      );

      final ledger = LedgerCalculator.rollUp(
        properties: [property1, archived],
        tenants: const [],
        transactions: [lateRecordedPayment],
        month: now,
      );

      expect(ledger.totalRentCollected, 0.0);
      expect(ledger.transactionCount, 0);
      expect(ledger.propertyBreakdown.keys, contains('prop-001'));
      expect(ledger.propertyBreakdown.keys, isNot(contains('prop-002')));
    });

    test('rollup classifies recurring types independently of category', () {
      final expenseCategorizedEb = ebBill.copyWith(
        category: TransactionCategory.EXPENSE,
      );

      final ledger = LedgerCalculator.rollUp(
        properties: [property1],
        tenants: const [],
        transactions: [expenseCategorizedEb],
        month: now,
      );

      expect(ledger.totalEbCollected, 850.0);
      expect(ledger.totalExpensesIncurred, 0.0);
      expect(ledger.propertyBreakdown['prop-001']!.ebCollected, 850.0);
    });

    test('rollup tracks water collections separately from other income', () {
      final ledger = LedgerCalculator.rollUp(
        properties: [property1],
        tenants: const [],
        transactions: [waterBill],
        month: now,
      );

      expect(ledger.totalWaterCollected, 300.0);
      expect(ledger.totalOtherIncome, 0.0);
      expect(ledger.propertyBreakdown['prop-001']!.waterCollected, 300.0);
      expect(ledger.totalIncome, 300.0);
    });

    test('rollup prorates pending dues for a mid-month lease start', () {
      final tenant = Tenant(
        tenantId: 'tenant-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        name: 'Mid-month tenant',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 10, 16),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime(2026, 10, 1),
        updatedAt: DateTime(2026, 10, 1),
      );

      final ledger = LedgerCalculator.rollUp(
        properties: [property1],
        tenants: [tenant],
        transactions: const [],
        month: now,
      );

      expect(ledger.pendingDues, closeTo(8258.06, 0.01));
      expect(ledger.pendingTenantCount, 1);
    });

    test('rollup charges a full month when the lease started earlier', () {
      final tenant = Tenant(
        tenantId: 'tenant-001',
        propertyId: 'prop-001',
        ownerId: 'user-001',
        name: 'Long-term tenant',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 9, 16),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime(2026, 9, 1),
        updatedAt: DateTime(2026, 9, 1),
      );

      final ledger = LedgerCalculator.rollUp(
        properties: [property1],
        tenants: [tenant],
        transactions: const [],
        month: now,
      );

      expect(ledger.pendingDues, 16000.0);
      expect(ledger.pendingTenantCount, 1);
    });
  });
}
