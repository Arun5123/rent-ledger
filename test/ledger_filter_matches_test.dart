import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/report.dart';

void main() {
  final now = DateTime(2026, 6, 15);
  final from = DateTime(2026, 6, 1);
  final to = DateTime(2026, 6, 30, 23, 59, 59);

  final txnRentCash = LedgerTransaction(
    transactionId: 'txn-1',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    tenantName: 'John Doe',
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 15000,
    paymentMethod: PaymentMethod.CASH,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnRentUPI = LedgerTransaction(
    transactionId: 'txn-2',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 12000,
    paymentMethod: PaymentMethod.UPI,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnRentBank = LedgerTransaction(
    transactionId: 'txn-3',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 18000,
    paymentMethod: PaymentMethod.BANK_TRANSFER,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnRentCheque = LedgerTransaction(
    transactionId: 'txn-4',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 15000,
    paymentMethod: PaymentMethod.CHEQUE,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnRentOther = LedgerTransaction(
    transactionId: 'txn-5',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 15000,
    paymentMethod: PaymentMethod.OTHER,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnMaintCash = LedgerTransaction(
    transactionId: 'txn-6',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    type: TransactionType.MAINTENANCE_FEE,
    category: TransactionCategory.EXPENSE,
    amount: 500,
    paymentMethod: PaymentMethod.CASH,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnWater = LedgerTransaction(
    transactionId: 'txn-7',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    type: TransactionType.WATER_BILL,
    category: TransactionCategory.EXPENSE,
    amount: 200,
    paymentMethod: PaymentMethod.UPI,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnOtherProp = LedgerTransaction(
    transactionId: 'txn-8',
    propertyId: 'prop-2',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',  // Added tenantId to test null propertyId correctly
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 10000,
    paymentMethod: PaymentMethod.CASH,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnOtherTenant = LedgerTransaction(
    transactionId: 'txn-9',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-2',
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 12000,
    paymentMethod: PaymentMethod.UPI,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
  );

  final txnSearch = LedgerTransaction(
    transactionId: 'txn-search-123',
    propertyId: 'prop-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    tenantName: 'Alice Smith',
    type: TransactionType.RENT_PAYMENT,
    category: TransactionCategory.INCOME,
    amount: 15000,
    paymentMethod: PaymentMethod.CASH,
    billingPeriod: '2026-06',
    recordedAt: now,
    createdBy: 'owner-1',
    createdAt: now,
    notes: 'Monthly rent payment',
  );

  group('LedgerFilter.matches', () {
    test('returns true when no filters are set', () {
      final filter = LedgerFilter(from: from, to: to);
      expect(filter.matches(txnRentCash), isTrue);
    });

    test('filters by propertyId', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnOtherProp), isFalse);
    });

    test('filters by tenantId', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        tenantId: 'tenant-1',
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnOtherTenant), isFalse);
    });

    test('filters by types (empty set = all)', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        types: {TransactionType.RENT_PAYMENT},
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnMaintCash), isFalse);
    });

    test('filters by types with multiple types', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        types: {TransactionType.RENT_PAYMENT, TransactionType.MAINTENANCE_FEE},
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnMaintCash), isTrue);
      expect(filter.matches(txnWater), isFalse);
    });

    test('filters by category INCOME', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        category: TransactionCategory.INCOME,
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnMaintCash), isFalse);
    });

    test('filters by category EXPENSE', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        category: TransactionCategory.EXPENSE,
      );
      expect(filter.matches(txnMaintCash), isTrue);
      expect(filter.matches(txnRentCash), isFalse);
    });

    test('filters by paymentMethod CASH', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        paymentMethod: PaymentMethod.CASH,
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnRentUPI), isFalse);
      expect(filter.matches(txnRentBank), isFalse);
    });

    test('filters by paymentMethod UPI', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        paymentMethod: PaymentMethod.UPI,
      );
      expect(filter.matches(txnRentUPI), isTrue);
      expect(filter.matches(txnRentCash), isFalse);
      expect(filter.matches(txnRentBank), isFalse);
    });

    test('filters by paymentMethod BANK_TRANSFER', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        paymentMethod: PaymentMethod.BANK_TRANSFER,
      );
      expect(filter.matches(txnRentBank), isTrue);
      expect(filter.matches(txnRentCash), isFalse);
    });

    test('filters by paymentMethod CHEQUE', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        paymentMethod: PaymentMethod.CHEQUE,
      );
      expect(filter.matches(txnRentCheque), isTrue);
      expect(filter.matches(txnRentCash), isFalse);
      expect(filter.matches(txnRentUPI), isFalse);
      expect(filter.matches(txnRentBank), isFalse);
      expect(filter.matches(txnRentOther), isFalse);
    });

    test('filters by paymentMethod OTHER', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        paymentMethod: PaymentMethod.OTHER,
      );
      expect(filter.matches(txnRentOther), isTrue);
      expect(filter.matches(txnRentCash), isFalse);
      expect(filter.matches(txnRentUPI), isFalse);
      expect(filter.matches(txnRentBank), isFalse);
      expect(filter.matches(txnRentCheque), isFalse);
    });

    test('filters date range - transaction within range', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
      );
      expect(filter.matches(txnRentCash), isTrue);
    });

    test('filters date range - transaction before from', () {
      final earlier = DateTime(2026, 5, 15);
      final txnEarlier = txnRentCash.copyWith(recordedAt: earlier);
      final filter = LedgerFilter(from: from, to: to);
      expect(filter.matches(txnEarlier), isFalse);
    });

    test('filters date range - transaction after to', () {
      final later = DateTime(2026, 7, 1);
      final txnLater = txnRentCash.copyWith(recordedAt: later);
      final filter = LedgerFilter(from: from, to: to);
      expect(filter.matches(txnLater), isFalse);
    });

    test('filters date range - exact from boundary', () {
      final onFrom = txnRentCash.copyWith(recordedAt: from);
      final filter = LedgerFilter(from: from, to: to);
      expect(filter.matches(onFrom), isTrue);
    });

    test('filters date range - exact to boundary', () {
      final onTo = txnRentCash.copyWith(recordedAt: to);
      final filter = LedgerFilter(from: from, to: to);
      expect(filter.matches(onTo), isTrue);
    });

    test('filters search in notes', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'Monthly',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('filters search in tenantName', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'Alice',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('filters search in transactionId', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'search-123',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('filters search in type label (Rent)', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'Rent',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('filters search case-insensitive', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'alice',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('filters search partial match', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'mont',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('filters search - no match', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'nonexistent',
      );
      expect(filter.matches(txnSearch), isFalse);
    });

    test('filters search empty string = all', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: '',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('filters search whitespace only = all', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: '   ',
      );
      expect(filter.matches(txnSearch), isTrue);
    });

    test('combines propertyId and tenantId filters', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
        tenantId: 'tenant-1',
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnOtherTenant), isFalse);
      expect(filter.matches(txnOtherProp), isFalse);
    });

    test('combines paymentMethod and category filters', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        category: TransactionCategory.INCOME,
        paymentMethod: PaymentMethod.UPI,
      );
      expect(filter.matches(txnRentUPI), isTrue);
      expect(filter.matches(txnRentCash), isFalse);
      expect(filter.matches(txnMaintCash), isFalse);
    });

    test('combines types, category, and paymentMethod', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        types: {TransactionType.RENT_PAYMENT, TransactionType.MAINTENANCE_FEE},
        category: TransactionCategory.INCOME,
        paymentMethod: PaymentMethod.CASH,
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnMaintCash), isFalse); // wrong category
      expect(filter.matches(txnRentUPI), isFalse); // wrong payment method
      expect(filter.matches(txnWater), isFalse); // wrong type
    });

    test('combines propertyId, tenantId, types, category, paymentMethod, date range, and search', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
        tenantId: 'tenant-1',
        types: {TransactionType.RENT_PAYMENT},
        category: TransactionCategory.INCOME,
        paymentMethod: PaymentMethod.CASH,
        search: 'Monthly',
      );
      expect(filter.matches(txnSearch), isTrue);
      expect(filter.matches(txnOtherTenant), isFalse);
      expect(filter.matches(txnOtherProp), isFalse);
      expect(filter.matches(txnRentUPI), isFalse);
      expect(filter.matches(txnMaintCash), isFalse);
    });

    test('types filter empty includes all transactions', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        types: {},
      );
      expect(filter.matches(txnRentCash), isTrue);
      expect(filter.matches(txnMaintCash), isTrue);
      expect(filter.matches(txnWater), isTrue);
    });

    test('null propertyId matches any property', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        tenantId: 'tenant-1',
      );
      expect(filter.matches(txnRentCash), isTrue); // prop-1
      expect(filter.matches(txnOtherProp), isTrue); // prop-2, same tenant
    });

    test('null tenantId matches any tenant', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
      );
      expect(filter.matches(txnRentCash), isTrue); // tenant-1
      expect(filter.matches(txnOtherTenant), isTrue); // tenant-2, same property
    });

    test('search matches EB_BILL type label', () {
      final txnEb = LedgerTransaction(
        transactionId: 'txn-eb-1',
        propertyId: 'prop-1',
        ownerId: 'owner-1',
        type: TransactionType.EB_BILL,
        category: TransactionCategory.EXPENSE,
        amount: 1000,
        paymentMethod: PaymentMethod.UPI,
        billingPeriod: '2026-06',
        recordedAt: now,
        createdBy: 'owner-1',
        createdAt: now,
      );
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'Electricity',
      );
      expect(filter.matches(txnEb), isTrue);
    });

    test('search matches MAINTENANCE_FEE type label', () {
      final filter = LedgerFilter(
        from: from,
        to: to,
        search: 'Maintenance',
      );
      expect(filter.matches(txnMaintCash), isTrue);
    });
  });

  group('LedgerFilter.copyWith', () {
    test('copies all fields when none provided', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
        tenantId: 'tenant-1',
        types: {TransactionType.RENT_PAYMENT},
        category: TransactionCategory.INCOME,
        paymentMethod: PaymentMethod.CASH,
        search: 'test',
      );
      final copy = original.copyWith();
      expect(copy, equals(original));
    });

    test('updates from and to', () {
      final original = LedgerFilter(from: from, to: to);
      final newFrom = DateTime(2026, 7, 1);
      final newTo = DateTime(2026, 7, 31, 23, 59, 59);
      final copy = original.copyWith(from: newFrom, to: newTo);
      expect(copy.from, equals(newFrom));
      expect(copy.to, equals(newTo));
      expect(copy.propertyId, isNull);
    });

    test('updates propertyId', () {
      final original = LedgerFilter(from: from, to: to, propertyId: 'prop-1');
      final copy = original.copyWith(propertyId: 'prop-2');
      expect(copy.propertyId, equals('prop-2'));
    });

    test('does not clear propertyId when passing null (use clearProperty)', () {
      final original = LedgerFilter(from: from, to: to, propertyId: 'prop-1');
      final copy = original.copyWith(propertyId: null);
      expect(copy.propertyId, equals('prop-1')); // null is ignored with ?? operator
    });

    test('updates tenantId', () {
      final original = LedgerFilter(from: from, to: to, tenantId: 'tenant-1');
      final copy = original.copyWith(tenantId: 'tenant-2');
      expect(copy.tenantId, equals('tenant-2'));
    });

    test('does not clear tenantId when passing null (use clearTenant)', () {
      final original = LedgerFilter(from: from, to: to, tenantId: 'tenant-1');
      final copy = original.copyWith(tenantId: null);
      expect(copy.tenantId, equals('tenant-1')); // null is ignored with ?? operator
    });

    test('updates types', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        types: {TransactionType.RENT_PAYMENT},
      );
      final copy = original.copyWith(types: {TransactionType.MAINTENANCE_FEE});
      expect(copy.types, equals({TransactionType.MAINTENANCE_FEE}));
    });

    test('updates category', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        category: TransactionCategory.INCOME,
      );
      final copy = original.copyWith(category: TransactionCategory.EXPENSE);
      expect(copy.category, equals(TransactionCategory.EXPENSE));
    });

    test('does not clear category when passing null (use clearCategory)', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        category: TransactionCategory.INCOME,
      );
      final copy = original.copyWith(category: null);
      expect(copy.category, equals(TransactionCategory.INCOME)); // null ignored
    });

    test('updates paymentMethod', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        paymentMethod: PaymentMethod.CASH,
      );
      final copy = original.copyWith(paymentMethod: PaymentMethod.UPI);
      expect(copy.paymentMethod, equals(PaymentMethod.UPI));
    });

    test('does not clear paymentMethod when passing null', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        paymentMethod: PaymentMethod.CASH,
      );
      final copy = original.copyWith(paymentMethod: null);
      expect(copy.paymentMethod, equals(PaymentMethod.CASH)); // null ignored
    });

    test('updates search', () {
      final original = LedgerFilter(from: from, to: to, search: 'old');
      final copy = original.copyWith(search: 'new');
      expect(copy.search, equals('new'));
    });
  });

  group('LedgerFilter.clearProperty', () {
    test('clears propertyId but keeps other filters', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
        tenantId: 'tenant-1',
        types: {TransactionType.RENT_PAYMENT},
        category: TransactionCategory.INCOME,
        paymentMethod: PaymentMethod.CASH,
        search: 'test',
      );
      final cleared = original.clearProperty();
      expect(cleared.propertyId, isNull);
      expect(cleared.tenantId, equals('tenant-1'));
      expect(cleared.types, equals({TransactionType.RENT_PAYMENT}));
      expect(cleared.category, equals(TransactionCategory.INCOME));
      expect(cleared.paymentMethod, equals(PaymentMethod.CASH));
      expect(cleared.search, equals('test'));
      expect(cleared.from, equals(from));
      expect(cleared.to, equals(to));
    });
  });

  group('LedgerFilter.clearTenant', () {
    test('clears tenantId but keeps other filters', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
        tenantId: 'tenant-1',
        types: {TransactionType.RENT_PAYMENT},
        category: TransactionCategory.INCOME,
        paymentMethod: PaymentMethod.CASH,
        search: 'test',
      );
      final cleared = original.clearTenant();
      expect(cleared.tenantId, isNull);
      expect(cleared.propertyId, equals('prop-1'));
      expect(cleared.types, equals({TransactionType.RENT_PAYMENT}));
      expect(cleared.category, equals(TransactionCategory.INCOME));
      expect(cleared.paymentMethod, equals(PaymentMethod.CASH));
      expect(cleared.search, equals('test'));
      expect(cleared.from, equals(from));
      expect(cleared.to, equals(to));
    });
  });

  group('LedgerFilter.clearCategory', () {
    test('clears category but keeps other filters', () {
      final original = LedgerFilter(
        from: from,
        to: to,
        propertyId: 'prop-1',
        tenantId: 'tenant-1',
        types: {TransactionType.RENT_PAYMENT},
        category: TransactionCategory.INCOME,
        paymentMethod: PaymentMethod.CASH,
        search: 'test',
      );
      final cleared = original.clearCategory();
      expect(cleared.category, isNull);
      expect(cleared.propertyId, equals('prop-1'));
      expect(cleared.tenantId, equals('tenant-1'));
      expect(cleared.types, equals({TransactionType.RENT_PAYMENT}));
      expect(cleared.paymentMethod, equals(PaymentMethod.CASH));
      expect(cleared.search, equals('test'));
      expect(cleared.from, equals(from));
      expect(cleared.to, equals(to));
    });
  });

  group('LedgerFilter factory constructors', () {
    test('thisMonth creates filter for current month', () {
      final filter = LedgerFilter.thisMonth();
      final now = DateTime.now();
      expect(filter.from, equals(DateTime(now.year, now.month)));
      expect(filter.to, equals(DateTime(now.year, now.month + 1, 0, 23, 59, 59)));
    });

    test('financialYear creates filter for Indian financial year', () {
      final filter = LedgerFilter.financialYear(2025);
      expect(filter.from, equals(DateTime(2025, 4)));
      expect(filter.to, equals(DateTime(2026, 3, 31, 23, 59, 59)));
    });
  });
}
