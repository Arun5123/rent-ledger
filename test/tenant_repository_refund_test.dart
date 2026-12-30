import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/repositories/tenant_repository_impl.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/core/errors/app_exception.dart';
import 'package:rentledger/data/repositories/offline_mutation_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppException> _testThrowsAppException(
  Future<void> Function() fn,
) async {
  try {
    await fn();
    throw AssertionError('Expected AppException to be thrown');
  } on AppException catch (e) {
    return e;
  } catch (e) {
    rethrow;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeFirebaseFirestore mockFirestore;
  late FirestoreTenantRepository repository;
  late String testUid;
  late Tenant testTenant;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await SharedPreferences.getInstance();
    mockFirestore = FakeFirebaseFirestore();
    repository = FirestoreTenantRepository(
      firestore: mockFirestore,
      mutationQueue: OfflineMutationQueue(
        firestore: mockFirestore,
        preferences: preferences,
      ),
    );
    testUid = 'u1';

    testTenant = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: testUid,
      name: 'Test Tenant',
      phone: '9876543210',
      email: 'test@example.com',
      advanceDepositAmount: 20000,
      leaseStartDate: DateTime(2026, 1, 1),
      status: TenantStatus.EXITED,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
  });

  /// Builds a tenant with exit details for seeding.
  Tenant tenantWithExit({
    double depositRefunded = 0,
    PaymentMethod? refundPaymentMethod,
    String? refundTransactionRef,
  }) {
    return testTenant.copyWith(
      exitDetails: TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        depositRefunded: depositRefunded,
        refundPaymentMethod: refundPaymentMethod,
        refundTransactionRef: refundTransactionRef,
      ),
    );
  }

  /// Seeds a tenant document into Firestore.
  Future<void> seedTenant(Tenant tenant) async {
    final path =
        'users/$testUid/properties/${tenant.propertyId}/tenants/${tenant.tenantId}';
    await mockFirestore.doc(path).set(tenant.toJson());
  }

  /// Reads the stored tenant exit details from Firestore.
  Future<TenantExitDetails?> readExitDetails(Tenant tenant) async {
    final path =
        'users/$testUid/properties/${tenant.propertyId}/tenants/${tenant.tenantId}';
    final snapshot = await mockFirestore.doc(path).get();
    final data = snapshot.data();
    if (data == null) return null;
    return Tenant.fromJson(tenant.tenantId, data).exitDetails;
  }

  /// Reads all transaction documents stored under the property's transactions
  /// collection.
  Future<List<LedgerTransaction>> readTransactions(String propertyId) async {
    final path = 'users/$testUid/properties/$propertyId/transactions';
    final snapshot = await mockFirestore.collection(path).get();
    return snapshot.docs
        .map((doc) => LedgerTransaction.fromJson(doc.id, doc.data()))
        .toList();
  }

  group('recordSecurityDepositRefund', () {
    test('updates depositRefunded, payment method and transaction ref', () async {
      // Arrange: tenant with an existing partial refund
      final tenant = tenantWithExit(depositRefunded: 5000);
      await seedTenant(tenant);

      // Act
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 3000,
        paymentMethod: PaymentMethod.UPI,
        transactionRef: 'TXN123',
      );

      // Assert: exit details updated
      final exit = await readExitDetails(tenant);
      expect(exit, isNotNull);
      expect(exit!.depositRefunded, 8000);
      expect(exit.refundPaymentMethod, PaymentMethod.UPI);
      expect(exit.refundTransactionRef, 'TXN123');

      // Assert: ADVANCE_REFUND transaction created
      final txns = await readTransactions(tenant.propertyId);
      expect(txns.length, 1);
      expect(txns.first.type, TransactionType.ADVANCE_REFUND);
      expect(txns.first.category, TransactionCategory.EXPENSE);
      expect(txns.first.amount, 3000);
      expect(txns.first.paymentMethod, PaymentMethod.UPI);
      expect(txns.first.notes, 'Security deposit refund (Ref: TXN123)');
    });

    test('accumulates depositRefunded across multiple refunds', () async {
      // Arrange: tenant already refunded 5000
      final tenant = tenantWithExit(depositRefunded: 5000);
      await seedTenant(tenant);

      // Act: first refund of 3000
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 3000,
        paymentMethod: PaymentMethod.BANK_TRANSFER,
        transactionRef: 'TXN001',
      );

      // Act: second refund of 2000
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 2000,
        paymentMethod: PaymentMethod.UPI,
        transactionRef: 'TXN002',
      );

      // Assert: total refunded = 5000 + 3000 + 2000 = 10000
      final exit = await readExitDetails(tenant);
      expect(exit, isNotNull);
      expect(exit!.depositRefunded, 10000);
      expect(exit.refundPaymentMethod, PaymentMethod.UPI);
      expect(exit.refundTransactionRef, 'TXN002');

      final txns = await readTransactions(tenant.propertyId);
      expect(txns.length, 2);
    });

    test('throws AppException when tenant document does not exist', () async {
      // Arrange: no document seeded for this tenant
      final tenant = tenantWithExit(depositRefunded: 0);

      // Act & Assert
      final exception = await _testThrowsAppException(
        () => repository.recordSecurityDepositRefund(
          uid: testUid,
          tenant: tenant,
          refundAmount: 1000,
          paymentMethod: PaymentMethod.UPI,
          transactionRef: null,
        ),
      );
      expect(
        exception,
        const AppException('That tenant record no longer exists.'),
      );
    });

    test('throws AppException when tenant has no exit settlement records', () async {
      // Arrange: tenant document exists but with no exit details
      final tenant = testTenant.copyWith(exitDetails: null);
      await seedTenant(tenant);

      // Act & Assert
      final exception = await _testThrowsAppException(
        () => repository.recordSecurityDepositRefund(
          uid: testUid,
          tenant: tenant,
          refundAmount: 1000,
          paymentMethod: PaymentMethod.UPI,
          transactionRef: null,
        ),
      );
      expect(
        exception,
        const AppException('Tenant has no exit settlement records.'),
      );
    });

    test('throws AppException when tenant status is not exited', () async {
      // Arrange: tenant with exitDetails but ACTIVE status
      final tenant = testTenant.copyWith(
        status: TenantStatus.ACTIVE,
        exitDetails: TenantExitDetails(
          exitedAt: DateTime(2026, 3, 15),
          advanceDeposit: 20000,
        ),
      );
      await seedTenant(tenant);

      // Act & Assert
      final exception = await _testThrowsAppException(
        () => repository.recordSecurityDepositRefund(
          uid: testUid,
          tenant: tenant,
          refundAmount: 1000,
          paymentMethod: PaymentMethod.UPI,
          transactionRef: null,
        ),
      );
      expect(
        exception,
        const AppException('Tenant has no exit settlement records.'),
      );
    });

    test('stores null refundTransactionRef when not provided', () async {
      // Arrange
      final tenant = tenantWithExit(depositRefunded: 0);
      await seedTenant(tenant);

      // Act
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 1000,
        paymentMethod: PaymentMethod.BANK_TRANSFER,
        transactionRef: null,
      );

      // Assert
      final exit = await readExitDetails(tenant);
      expect(exit, isNotNull);
      expect(exit!.refundTransactionRef, isNull);
      expect(exit.refundPaymentMethod, PaymentMethod.BANK_TRANSFER);
    });

    test('writes empty notes when transactionRef is null or empty', () async {
      // Arrange
      final tenant = tenantWithExit(depositRefunded: 0);
      await seedTenant(tenant);

      // Act: null transactionRef
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 1000,
        paymentMethod: PaymentMethod.UPI,
        transactionRef: null,
      );

      // Act: empty transactionRef
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 1000,
        paymentMethod: PaymentMethod.UPI,
        transactionRef: '',
      );

      final txns = await readTransactions(tenant.propertyId);
      expect(txns.length, 2);
      for (final txn in txns) {
        expect(txn.notes, 'Security deposit refund');
      }
    });

    test('records security deposit refund transaction with periodStart/periodEnd set', () async {
      // Arrange: tenant with exit details
      final tenant = tenantWithExit(depositRefunded: 0);
      await seedTenant(tenant);

      // Act: first refund
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 3000,
        paymentMethod: PaymentMethod.UPI,
        transactionRef: 'TXN123',
      );

      // Assert: exit details updated
      final exit = await readExitDetails(tenant);
      expect(exit, isNotNull);
      expect(exit!.depositRefunded, 3000);
      expect(exit.refundPaymentMethod, PaymentMethod.UPI);
      expect(exit.refundTransactionRef, 'TXN123');

      // Assert: ADVANCE_REFUND transaction with period boundaries
      final txns = await readTransactions(tenant.propertyId);
      expect(txns.length, 1);
      final refundTxn = txns.first;
      expect(refundTxn.type, TransactionType.ADVANCE_REFUND);
      expect(refundTxn.category, TransactionCategory.EXPENSE);
      expect(refundTxn.amount, 3000);
      expect(refundTxn.paymentMethod, PaymentMethod.UPI);
      expect(refundTxn.notes, 'Security deposit refund (Ref: TXN123)');
      // Regression: verify periodStart and periodEnd are set (non-null month boundaries)
      expect(refundTxn.periodStart, isNotNull);
      expect(refundTxn.periodEnd, isNotNull);

      // Act: second refund
      await repository.recordSecurityDepositRefund(
        uid: testUid,
        tenant: tenant,
        refundAmount: 2000,
        paymentMethod: PaymentMethod.BANK_TRANSFER,
        transactionRef: 'TXN456',
      );

      // Assert: accumulated refund
      final exit2 = await readExitDetails(tenant);
      expect(exit2, isNotNull);
      expect(exit2!.depositRefunded, 5000);

      // Assert: second transaction with period boundaries
      final txns2 = await readTransactions(tenant.propertyId);
      expect(txns2.length, 2);
      final secondTxn = txns2.last;
      expect(secondTxn.type, TransactionType.ADVANCE_REFUND);
      expect(secondTxn.amount, 2000);
      expect(secondTxn.paymentMethod, PaymentMethod.BANK_TRANSFER);
      expect(secondTxn.notes, 'Security deposit refund (Ref: TXN456)');
      // Regression: verify periodStart and periodEnd are set (non-null month boundaries)
      expect(secondTxn.periodStart, isNotNull);
      expect(secondTxn.periodEnd, isNotNull);
    });
  });
}
