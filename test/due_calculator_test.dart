import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/services/due_calculator.dart';

final _month = DateTime(2026, 3, 15);
final _leaseStart = DateTime(2026, 3, 1);

Property _property({
  String propertyId = 'p1',
  double baseRent = 10000,
  double baseMaintenance = 1000,
  ElectricityBillingType ebType = ElectricityBillingType.SUB_METER,
  double fixedEbAmount = 0,
  bool isArchived = false,
}) =>
    Property(
      propertyId: propertyId,
      propertyName: 'Flat 4B',
      address: '12 MG Road',
      city: 'Bengaluru',
      baseRent: baseRent,
      baseMaintenance: baseMaintenance,
      electricityBillingType: ebType,
      fixedEbAmount: fixedEbAmount,
      isArchived: isArchived,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Tenant _tenant({
  String tenantId = 't1',
  String propertyId = 'p1',
  bool isActive = true,
}) =>
    Tenant(
      tenantId: tenantId,
      propertyId: propertyId,
      ownerId: 'u1',
      name: 'Ravi',
      phone: '9876543210',
      advanceDepositAmount: 20000,
      leaseStartDate: _leaseStart,
      status: isActive ? TenantStatus.ACTIVE : TenantStatus.EXITED,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

LedgerTransaction _txn({
  String tenantId = 't1',
  required TransactionType type,
  double amount = 0,
  bool isIncome = true,
  String billingPeriod = '2026-03',
  bool isReversal = false,
}) =>
    LedgerTransaction(
      transactionId: 'txn1',
      propertyId: 'p1',
      ownerId: 'u1',
      tenantId: tenantId,
      type: type,
      category: isIncome ? TransactionCategory.INCOME : TransactionCategory.EXPENSE,
      amount: amount,
      paymentMethod: PaymentMethod.UPI,
      billingPeriod: billingPeriod,
      recordedAt: DateTime(2026, 3, 10),
      isReversal: isReversal,
      createdBy: 'u1',
      createdAt: DateTime(2026, 3, 10),
    );

void main() {
  group('DueCalculator.forActiveTenants', () {
    test('computes rent + maintenance due when nothing paid', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [_property()],
        tenants: [_tenant()],
        transactions: const [],
        month: _month,
      );

      expect(dues.length, 1);
      expect(dues.first.dueAmount, 11000);
      expect(dues.first.duePeriods, ['2026-03']);
    });

    test('marks fully paid tenant as no due', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [_property()],
        tenants: [_tenant()],
        transactions: [
          _txn(type: TransactionType.RENT_PAYMENT, amount: 10000),
          _txn(type: TransactionType.MAINTENANCE_FEE, amount: 1000),
        ],
        month: _month,
      );

      expect(dues.isEmpty, isTrue);
    });

    test('allocates partial payment, reducing due by amount paid', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [_property()],
        tenants: [_tenant()],
        transactions: [
          _txn(type: TransactionType.RENT_PAYMENT, amount: 5000),
        ],
        month: _month,
      );

      expect(dues.length, 1);
      expect(dues.first.dueAmount, 6000);
      expect(dues.first.paidAmount, 5000);
    });

    test('waiver reduces expected amount', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [_property()],
        tenants: [_tenant()],
        transactions: [
          _txn(type: TransactionType.WAIVER, amount: 2000, isIncome: false),
        ],
        month: _month,
      );

      expect(dues.length, 1);
      expect(dues.first.dueAmount, 9000);
    });

    test('skips inactive tenants', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [_property()],
        tenants: [_tenant(isActive: false)],
        transactions: const [],
        month: _month,
      );

      expect(dues.isEmpty, isTrue);
    });

    test('skips tenants on archived properties', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [_property(isArchived: true)],
        tenants: [_tenant()],
        transactions: const [],
        month: _month,
      );

      expect(dues.isEmpty, isTrue);
    });

    test('skips tenants whose lease starts after reference month', () {
      final dues = DueCalculator.forActiveTenants(
        properties: [_property()],
        tenants: [
          Tenant(
            tenantId: 't2',
            propertyId: 'p1',
            ownerId: 'u1',
            name: 'Later',
            phone: '9999999999',
            advanceDepositAmount: 0,
            leaseStartDate: DateTime(2026, 5, 1),
            status: TenantStatus.ACTIVE,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          )
        ],
        transactions: const [],
        month: _month,
      );

      expect(dues.isEmpty, isTrue);
    });

    test('includes FIXED electricity charge in expected amount', () {
      final property = _property(
        ebType: ElectricityBillingType.FIXED,
        fixedEbAmount: 500,
      );
      final tenant = _tenant(propertyId: property.propertyId);
      final dues = DueCalculator.forActiveTenants(
        properties: [property],
        tenants: [tenant],
        transactions: const [],
        month: _month,
      );

      expect(dues.length, 1);
      expect(dues.first.dueAmount, 11500);
    });

    test('does not charge FIXED electricity when amount is zero', () {
      final property = _property(
        ebType: ElectricityBillingType.FIXED,
        fixedEbAmount: 0,
      );
      final tenant = _tenant(propertyId: property.propertyId);
      final dues = DueCalculator.forActiveTenants(
        properties: [property],
        tenants: [tenant],
        transactions: const [],
        month: _month,
      );

      expect(dues.length, 1);
      expect(dues.first.dueAmount, 11000);
    });

    test('DIRECT_EB property carries no electricity due', () {
      final property = _property(ebType: ElectricityBillingType.DIRECT_EB);
      final tenant = _tenant(propertyId: property.propertyId);
      final dues = DueCalculator.forActiveTenants(
        properties: [property],
        tenants: [tenant],
        transactions: const [],
        month: _month,
      );

      expect(dues.length, 1);
      expect(dues.first.dueAmount, 11000);
    });
  });
}
