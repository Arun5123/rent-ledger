import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/core/errors/app_exception.dart';
import 'package:rentledger/core/utils/formatters.dart';
import 'package:rentledger/data/repositories/offline_mutation_queue.dart';
import 'package:rentledger/data/repositories/tenant_repository_impl.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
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
  late Property testProperty;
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

    testProperty = Property(
      propertyId: 'p1',
      propertyName: 'Green Apartments',
      address: '123 Main Street',
      city: 'Bangalore',
      baseRent: 15000,
      baseMaintenance: 2000,
      currentStatus: PropertyStatus.VACANT,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    await mockFirestore
        .doc('users/$testUid/properties/p1')
        .set(testProperty.toJson());

    testTenant = Tenant(
      tenantId: '',
      propertyId: 'p1',
      ownerId: testUid,
      name: 'Ramesh Kumar',
      phone: '9876543210',
      email: 'ramesh@example.com',
      advanceDepositAmount: 30000,
      leaseStartDate: DateTime(2026, 2, 1),
      status: TenantStatus.ACTIVE,
      createdAt: DateTime(2026, 2, 1),
      updatedAt: DateTime(2026, 2, 1),
    );
  });

  /// Reads the stored tenant document.
  Future<Map<String, dynamic>?> readTenantDoc(String tenantId) async {
    final path =
        'users/$testUid/properties/${testProperty.propertyId}/tenants/$tenantId';
    final snapshot = await mockFirestore.doc(path).get();
    return snapshot.data();
  }

  /// Reads the stored property document.
  Future<Map<String, dynamic>?> readPropertyDoc() async {
    final snapshot =
        await mockFirestore.doc('users/$testUid/properties/p1').get();
    return snapshot.data();
  }

  /// Reads all transactions stored under the property.
  Future<List<LedgerTransaction>> readTransactions() async {
    final path = 'users/$testUid/properties/${testProperty.propertyId}/transactions';
    final snapshot = await mockFirestore.collection(path).get();
    return snapshot.docs
        .map((doc) => LedgerTransaction.fromJson(doc.id, doc.data()))
        .toList(growable: false);
  }

  group('onboardTenant', () {
    test('creates tenant, occupies property and returns tenant id', () async {
      // Act
      final id = await repository.onboardTenant(
        testUid,
        testTenant,
      );

      // Assert: tenant document created with generated id and ownership
      expect(id, isNotEmpty);
      final tenantDoc = await readTenantDoc(id);
      expect(tenantDoc, isNotNull);
      expect(tenantDoc!['tenantId'], id);
      expect(tenantDoc['ownerId'], testUid);
      expect(tenantDoc['propertyId'], 'p1');
      expect(tenantDoc['name'], 'Ramesh Kumar');
      expect(tenantDoc['phone'], '9876543210');
      expect(tenantDoc['status'], TenantStatus.ACTIVE.name);
      expect(tenantDoc['advanceDepositAmount'], 30000.0);

      // Assert: property flipped to OCCUPIED
      final propertyDoc = await readPropertyDoc();
      expect(propertyDoc!['currentStatus'], PropertyStatus.OCCUPIED.name);
    });

    test('records an ADVANCE_RECEIVED income transaction when advance > 0',
        () async {
      // Arrange
      final now = DateTime(2026, 2, 1);
      final advanceTransaction = LedgerTransaction(
        transactionId: '',
        propertyId: 'p1',
        ownerId: testUid,
        tenantName: 'Ramesh Kumar',
        type: TransactionType.ADVANCE_RECEIVED,
        category: TransactionCategory.INCOME,
        amount: 30000,
        paymentMethod: PaymentMethod.CASH,
        billingPeriod: '2026-02',
        periodStart: Formatters.monthStart(now),
        periodEnd: Formatters.monthEnd(now),
        notes: 'Advance deposit',
        recordedAt: now,
        createdBy: testUid,
        createdAt: now,
      );

      // Act
      await repository.onboardTenant(
        testUid,
        testTenant,
        advanceTransaction: advanceTransaction,
      );

      // Assert
      final transactions = await readTransactions();
      expect(transactions, hasLength(1));
      expect(transactions.first.type, TransactionType.ADVANCE_RECEIVED);
      expect(transactions.first.category, TransactionCategory.INCOME);
      expect(transactions.first.amount, 30000);
      expect(transactions.first.tenantId, isNotEmpty);
      expect(transactions.first.tenantName, 'Ramesh Kumar');
      expect(transactions.first.periodStart, DateTime(2026, 2, 1));
      expect(transactions.first.periodEnd, DateTime(2026, 2, 28, 23, 59, 59));
    });

    test('does not record a transaction when advance is 0', () async {
      // Arrange: no advance
      final noAdvance = testTenant.copyWith(advanceDepositAmount: 0);

      // Act
      await repository.onboardTenant(testUid, noAdvance);

      // Assert: no transaction documents
      final transactions = await readTransactions();
      expect(transactions, isEmpty);

      // But property still occupied and tenant created
      final propertyDoc = await readPropertyDoc();
      expect(propertyDoc!['currentStatus'], PropertyStatus.OCCUPIED.name);
    });

    test('throws AppException when the property no longer exists', () async {
      // Arrange: delete the property first
      await mockFirestore.doc('users/$testUid/properties/p1').delete();

      // Act + Assert
      final error = await _testThrowsAppException(
        () => repository.onboardTenant(testUid, testTenant),
      );
      expect(error.toString(), contains('no longer exists'));
    });
  });
}
