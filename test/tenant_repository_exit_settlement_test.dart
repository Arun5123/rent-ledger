import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/repositories/tenant_repository_impl.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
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
      propertyName: 'Flat 4B',
      address: '12 MG Road',
      city: 'Bengaluru',
      currentStatus: PropertyStatus.OCCUPIED,
      electricityBillingType: ElectricityBillingType.SUB_METER,
      currentEbMeterReading: 1000,
      ratePerUnit: 8,
      baseRent: 10000,
      baseMaintenance: 500,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

    testTenant = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: testUid,
      name: 'Ravi',
      phone: '9876543210',
      advanceDepositAmount: 20000,
      leaseStartDate: DateTime(2026, 1, 1),
      status: TenantStatus.ACTIVE,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
  });

  /// Seeds a tenant document into Firestore.
  Future<void> seedTenant(Tenant tenant) async {
    final path =
        'users/$testUid/properties/${tenant.propertyId}/tenants/${tenant.tenantId}';
    await mockFirestore.doc(path).set(tenant.toJson());
  }

  /// Seeds a property document into Firestore.
  Future<void> seedProperty(Property property) async {
    final path = 'users/$testUid/properties/${property.propertyId}';
    await mockFirestore.doc(path).set(property.toJson());
  }

  /// Reads the stored tenant document from Firestore.
  Future<Tenant?> readTenant(String propertyId, String tenantId) async {
    final path =
        'users/$testUid/properties/$propertyId/tenants/$tenantId';
    final snapshot = await mockFirestore.doc(path).get();
    final data = snapshot.data();
    if (data == null) return null;
    return Tenant.fromJson(tenantId, data);
  }

  /// Reads the stored property document from Firestore.
  Future<Property?> readProperty(String propertyId) async {
    final path = 'users/$testUid/properties/$propertyId';
    final snapshot = await mockFirestore.doc(path).get();
    final data = snapshot.data();
    if (data == null) return null;
    return Property.fromJson(propertyId, data);
  }

  /// Reads all transaction documents stored under the property's transactions collection.
  Future<List<LedgerTransaction>> readTransactions(String propertyId) async {
    final path = 'users/$testUid/properties/$propertyId/transactions';
    final snapshot = await mockFirestore.collection(path).get();
    return snapshot.docs
        .map((doc) => LedgerTransaction.fromJson(doc.id, doc.data()))
        .toList(growable: false);
  }

  group('settleExit - standard exit with full settlement (refund due)', () {
    test('marks tenant exited, sets exit details, marks property vacant, and records advance refund', () async {
      // Arrange: active tenant and occupied property
      await seedTenant(testTenant);
      await seedProperty(testProperty);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 9100,
        amountDueFromTenant: 0,
        amountPaidByTenant: 0,
        refundPaymentMethod: PaymentMethod.UPI,
        refundTransactionRef: 'UTR-9876543210',
        handoverChecklist: <String>[],
      );

      // Act
      await repository.settleExit(
        uid: testUid,
        property: testProperty,
        tenant: testTenant,
        details: details,
      );

      // Assert: tenant marked exited with exit details
      final tenant = await readTenant(testTenant.propertyId, testTenant.tenantId);
      expect(tenant, isNotNull);
      expect(tenant!.status, TenantStatus.EXITED);
      final exit = tenant.exitDetails;
      expect(exit, isNotNull);
      expect(exit!.depositRefunded, 9100);
      expect(exit.refundPaymentMethod, PaymentMethod.UPI);
      expect(exit.refundTransactionRef, 'UTR-9876543210');

      // Assert: property marked vacant and meter reading stays at prior reading
      // (no final meter reading provided, so it is not overwritten)
      final property = await readProperty(testProperty.propertyId);
      expect(property, isNotNull);
      expect(property!.currentStatus, PropertyStatus.VACANT);
      expect(property.currentEbMeterReading, 1000);

      // Assert: ADVANCE_REFUND transaction recorded as expense
      final txns = await readTransactions(testProperty.propertyId);
      expect(txns.length, 1);
      expect(txns.first.type, TransactionType.ADVANCE_REFUND);
      expect(txns.first.category, TransactionCategory.EXPENSE);
      expect(txns.first.amount, 9100);
      expect(txns.first.paymentMethod, PaymentMethod.UPI);
    });

    test('carries final meter reading forward as property baseline for SUB_METER', () async {
      await seedTenant(testTenant);
      await seedProperty(testProperty);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 0,
        amountDueFromTenant: 0,
        amountPaidByTenant: 0,
        finalMeterReading: 1150,
        handoverChecklist: <String>[],
      );

      await repository.settleExit(
        uid: testUid,
        property: testProperty,
        tenant: testTenant,
        details: details,
      );

      final property = await readProperty(testProperty.propertyId);
      expect(property!.currentEbMeterReading, 1150);
    });

    test('keeps property OCCUPIED when other active tenants remain', () async {
      // Arrange: main tenant plus another active tenant
      await seedTenant(testTenant);
      await seedProperty(testProperty);

      final otherTenant = Tenant(
        tenantId: 't2',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Another',
        phone: '9999999999',
        advanceDepositAmount: 15000,
        leaseStartDate: DateTime(2026, 2, 1),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime(2026, 2, 1),
        updatedAt: DateTime(2026, 2, 1),
      );
      await seedTenant(otherTenant);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 0,
        amountDueFromTenant: 0,
        amountPaidByTenant: 0,
        handoverChecklist: <String>[],
      );

      await repository.settleExit(
        uid: testUid,
        property: testProperty,
        tenant: testTenant,
        details: details,
      );

      final property = await readProperty(testProperty.propertyId);
      expect(property!.currentStatus, PropertyStatus.OCCUPIED);
    });

    test('records tenant payment when amount paid > 0', () async {
      await seedTenant(testTenant);
      await seedProperty(testProperty);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 0,
        amountDueFromTenant: 5000,
        amountPaidByTenant: 5000,
        paymentMethod: PaymentMethod.UPI,
        handoverChecklist: <String>[],
      );

      await repository.settleExit(
        uid: testUid,
        property: testProperty,
        tenant: testTenant,
        details: details,
      );

      final txns = await readTransactions(testProperty.propertyId);
      final paymentTxns =
          txns.where((t) => t.type == TransactionType.RENT_PAYMENT).toList();
      expect(paymentTxns.length, 1);
      expect(paymentTxns.first.category, TransactionCategory.INCOME);
      expect(paymentTxns.first.amount, 5000);
      expect(paymentTxns.first.paymentMethod, PaymentMethod.UPI);
      // Regression: verify periodStart and periodEnd are set (non-null month boundaries)
      expect(paymentTxns.first.periodStart, isNotNull);
      expect(paymentTxns.first.periodEnd, isNotNull);
    });

    test('throws AppException when tenant document does not exist', () async {
      await seedProperty(testProperty);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 0,
        amountDueFromTenant: 0,
        amountPaidByTenant: 0,
        handoverChecklist: <String>[],
      );

      final exception = await _testThrowsAppException(
        () => repository.settleExit(
          uid: testUid,
          property: testProperty,
          tenant: testTenant,
          details: details,
        ),
      );
      expect(
        exception,
        const AppException('That tenant record no longer exists.'),
      );
    });

    test('throws AppException when tenant already exited', () async {
      // Arrange: tenant already exited
      final exitedTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.EXITED,
        exitDetails: TenantExitDetails(
          exitedAt: DateTime(2026, 1, 15),
          advanceDeposit: 20000,
          depositRefunded: 5000,
        ),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(exitedTenant);
      await seedProperty(testProperty);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 0,
        amountDueFromTenant: 0,
        amountPaidByTenant: 0,
        handoverChecklist: <String>[],
      );

      final exception = await _testThrowsAppException(
        () => repository.settleExit(
          uid: testUid,
          property: testProperty,
          tenant: testTenant,
          details: details,
        ),
      );
      expect(
        exception,
        const AppException('This tenant already has an exit settlement.'),
      );
    });

    test('throws AppException when validator rejects exit details', () async {
      await seedTenant(testTenant);
      await seedProperty(testProperty);

      // depositRefunded exceeds netSettlement -> validation failure
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 10000,
        pendingMaintenance: 500,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 20000, // exceeds net settlement of 9500
        amountDueFromTenant: 0,
        amountPaidByTenant: 0,
        handoverChecklist: <String>[],
      );

      final exception = await _testThrowsAppException(
        () => repository.settleExit(
          uid: testUid,
          property: testProperty,
          tenant: testTenant,
          details: details,
        ),
      );
      expect(
        exception,
        const AppException(
          'The refund cannot exceed the refundable settlement amount.',
        ),
      );
    });

    test('does NOT carry meter reading forward for DIRECT_EB properties', () async {
      final directEbProperty = Property(
        propertyId: 'p2',
        propertyName: 'Flat 4B',
        address: '12 MG Road',
        city: 'Bengaluru',
        currentStatus: PropertyStatus.OCCUPIED,
        electricityBillingType: ElectricityBillingType.DIRECT_EB,
        currentEbMeterReading: 0,
        ratePerUnit: 0,
        baseRent: 10000,
        baseMaintenance: 500,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final directEbTenant = Tenant(
        tenantId: 't2',
        propertyId: 'p2',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(directEbTenant);
      await seedProperty(directEbProperty);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 0,
        amountDueFromTenant: 0,
        amountPaidByTenant: 0,
        finalMeterReading: 9999,
        handoverChecklist: <String>[],
      );

      await repository.settleExit(
        uid: testUid,
        property: directEbProperty,
        tenant: directEbTenant,
        details: details,
      );

      final property = await readProperty(directEbProperty.propertyId);
      // For DIRECT_EB, final meter reading should not be carried forward
      expect(property!.currentEbMeterReading, 0);
    });

    test('settles with zero advance deposit and no refund', () async {
      final noDepositTenant = Tenant(
        tenantId: 't3',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 0,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(noDepositTenant);
      await seedProperty(testProperty);

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 0,
        pendingRent: 5000,
        pendingMaintenance: 0,
        pendingEb: 0,
        pendingOther: 0,
        deductions: const <Deduction>[],
        depositRefunded: 0,
        amountDueFromTenant: 5000,
        amountPaidByTenant: 0,
        handoverChecklist: <String>[],
      );

      await repository.settleExit(
        uid: testUid,
        property: testProperty,
        tenant: noDepositTenant,
        details: details,
      );

      final tenant = await readTenant(noDepositTenant.propertyId, noDepositTenant.tenantId);
      expect(tenant!.status, TenantStatus.EXITED);
      expect(tenant.exitDetails!.amountPaidByTenant, 0);
      expect(tenant.exitDetails!.amountDueFromTenant, 5000);
    });
  });

  test('persists painting, cleaning, and repairs deductions in exit details', () async {
    // Arrange: active tenant and occupied property
    await seedTenant(testTenant);
    await seedProperty(testProperty);

    final details = TenantExitDetails(
      exitedAt: DateTime(2026, 3, 15),
      advanceDeposit: 20000,
      pendingRent: 5000,
      pendingMaintenance: 500,
      pendingEb: 400,
      pendingOther: 0,
      deductions: const <Deduction>[
        Deduction(label: 'Painting & whitewashing', amount: 3000),
        Deduction(label: 'House deep cleaning', amount: 2500),
        Deduction(label: 'Plumbing repairs', amount: 1200),
      ],
      depositRefunded: 0,
      amountDueFromTenant: 12200,
      amountPaidByTenant: 0,
      handoverChecklist: <String>[],
    );

    // Act
    await repository.settleExit(
      uid: testUid,
      property: testProperty,
      tenant: testTenant,
      details: details,
    );

    // Assert: deductions are stored in exit details
    final tenant = await readTenant(testTenant.propertyId, testTenant.tenantId);
    expect(tenant, isNotNull);
    expect(tenant!.status, TenantStatus.EXITED);
    final exit = tenant.exitDetails;
    expect(exit, isNotNull);
    expect(exit!.deductions.length, 3);
    expect(
      exit.deductions.map((d) => d.label).toList(),
      containsAll(<String>[
        'Painting & whitewashing',
        'House deep cleaning',
        'Plumbing repairs',
      ]),
    );
    expect(exit.deductions.firstWhere((d) => d.label == 'Painting & whitewashing').amount, 3000);
    expect(exit.deductions.firstWhere((d) => d.label == 'House deep cleaning').amount, 2500);
    expect(exit.deductions.firstWhere((d) => d.label == 'Plumbing repairs').amount, 1200);
    expect(exit.totalDeductions, 6700);
    expect(exit.amountDueFromTenant, 12200);
    expect(exit.netSettlement, 7400);
  });

  test('settles exit with deductions fully refunded and partial payment accumulates correctly', () async {
    // Arrange: active tenant and occupied property
    await seedTenant(testTenant);
    await seedProperty(testProperty);

    final details = TenantExitDetails(
      exitedAt: DateTime(2026, 3, 15),
      advanceDeposit: 20000,
      pendingRent: 0,
      pendingMaintenance: 0,
      pendingEb: 0,
      pendingOther: 0,
      deductions: const <Deduction>[
        Deduction(label: 'Painting & whitewashing', amount: 5000),
        Deduction(label: 'Deep cleaning', amount: 1500),
      ],
      depositRefunded: 0,
      amountDueFromTenant: 6500,
      amountPaidByTenant: 0,
      handoverChecklist: <String>[],
    );

    // Act
    await repository.settleExit(
      uid: testUid,
      property: testProperty,
      tenant: testTenant,
      details: details,
    );

    // Assert: exit settled with deductions
    final tenant = await readTenant(testTenant.propertyId, testTenant.tenantId);
    expect(tenant!.status, TenantStatus.EXITED);
    expect(tenant.exitDetails!.totalDeductions, 6500);
    expect(tenant.exitDetails!.amountDueFromTenant, 6500);
    expect(tenant.exitDetails!.netSettlement, 13500);

    // Then: record partial payment toward outstanding dues (accumulates)
    await repository.recordPostExitSettlement(
      uid: testUid,
      tenant: tenant,
      amountPaid: 3000,
      paymentMethod: PaymentMethod.UPI,
    );
    final tenantAfterFirstPayment = await readTenant(
      testTenant.propertyId,
      testTenant.tenantId,
    );
    expect(tenantAfterFirstPayment!.exitDetails!.amountPaidByTenant, 3000);
    expect(tenantAfterFirstPayment.exitDetails!.amountDueFromTenant, 3500);

    // Then: record another partial payment
    await repository.recordPostExitSettlement(
      uid: testUid,
      tenant: tenantAfterFirstPayment,
      amountPaid: 3500,
      paymentMethod: PaymentMethod.CASH,
    );
    final tenantAfterSecondPayment = await readTenant(
      testTenant.propertyId,
      testTenant.tenantId,
    );
    expect(tenantAfterSecondPayment!.exitDetails!.amountPaidByTenant, 6500);
    expect(tenantAfterSecondPayment.exitDetails!.amountDueFromTenant, 0);
  });

  group('recordPostExitSettlement', () {
    test('records payment received from exited tenant and updates remaining due', () async {
      // Arrange: exited tenant with outstanding dues
      final exitedTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.EXITED,
        exitDetails: TenantExitDetails(
          exitedAt: DateTime(2026, 3, 15),
          advanceDeposit: 20000,
          pendingRent: 10000,
          pendingMaintenance: 500,
          pendingEb: 400,
          pendingOther: 0,
          deductions: const <Deduction>[],
          depositRefunded: 0,
          amountDueFromTenant: 10900,
          amountPaidByTenant: 0,
          handoverChecklist: <String>[],
        ),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(exitedTenant);
      await seedProperty(testProperty);

      // Act: pay 5000 of the 10900 due
      await repository.recordPostExitSettlement(
        uid: testUid,
        tenant: exitedTenant,
        amountPaid: 5000,
        paymentMethod: PaymentMethod.UPI,
        notes: 'Partial settlement payment',
      );

      // Assert: exit details updated
      final tenant = await readTenant(exitedTenant.propertyId, exitedTenant.tenantId);
      expect(tenant!.exitDetails!, isNotNull);
      expect(tenant.exitDetails!.amountPaidByTenant, 5000);
      expect(tenant.exitDetails!.amountDueFromTenant, 5900);

      // Assert: RENT_PAYMENT income transaction recorded
      final txns = await readTransactions(testProperty.propertyId);
      expect(txns.length, 1);
      expect(txns.first.type, TransactionType.RENT_PAYMENT);
      expect(txns.first.category, TransactionCategory.INCOME);
      expect(txns.first.amount, 5000);
      expect(txns.first.paymentMethod, PaymentMethod.UPI);
      expect(txns.first.notes, 'Partial settlement payment');
    });

    test('records full settlement payment reducing due to zero', () async {
      final exitedTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.EXITED,
        exitDetails: TenantExitDetails(
          exitedAt: DateTime(2026, 3, 15),
          advanceDeposit: 20000,
          pendingRent: 10000,
          pendingMaintenance: 500,
          pendingEb: 400,
          pendingOther: 0,
          deductions: const <Deduction>[],
          depositRefunded: 0,
          amountDueFromTenant: 10900,
          amountPaidByTenant: 0,
          handoverChecklist: <String>[],
        ),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(exitedTenant);
      await seedProperty(testProperty);

      await repository.recordPostExitSettlement(
        uid: testUid,
        tenant: exitedTenant,
        amountPaid: 10900,
        paymentMethod: PaymentMethod.BANK_TRANSFER,
      );

      final tenant = await readTenant(exitedTenant.propertyId, exitedTenant.tenantId);
      expect(tenant!.exitDetails!.amountPaidByTenant, 10900);
      expect(tenant.exitDetails!.amountDueFromTenant, 0);
    });

    test('accumulates amountPaidByTenant across multiple post-exit payments', () async {
      final exitedTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.EXITED,
        exitDetails: TenantExitDetails(
          exitedAt: DateTime(2026, 3, 15),
          advanceDeposit: 20000,
          pendingRent: 10000,
          pendingMaintenance: 500,
          pendingEb: 400,
          pendingOther: 0,
          deductions: const <Deduction>[],
          depositRefunded: 0,
          amountDueFromTenant: 10900,
          amountPaidByTenant: 3000,
          handoverChecklist: <String>[],
        ),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(exitedTenant);
      await seedProperty(testProperty);

      await repository.recordPostExitSettlement(
        uid: testUid,
        tenant: exitedTenant,
        amountPaid: 4000,
        paymentMethod: PaymentMethod.UPI,
      );
      await repository.recordPostExitSettlement(
        uid: testUid,
        tenant: exitedTenant,
        amountPaid: 2000,
        paymentMethod: PaymentMethod.CASH,
      );

      final tenant = await readTenant(exitedTenant.propertyId, exitedTenant.tenantId);
      // First: 3000+4000=7000 paid, 10900-4000=6900 due
      // Second: 7000+2000=9000 paid, 6900-2000=4900 due
      expect(tenant!.exitDetails!.amountPaidByTenant, 9000);
      expect(tenant.exitDetails!.amountDueFromTenant, 4900);
      final txns = await readTransactions(testProperty.propertyId);
      expect(txns.length, 2);
    });

    test('throws AppException when tenant document does not exist', () async {
      final exception = await _testThrowsAppException(
        () => repository.recordPostExitSettlement(
          uid: testUid,
          tenant: testTenant,
          amountPaid: 1000,
          paymentMethod: PaymentMethod.UPI,
        ),
      );
      expect(
        exception,
        const AppException('That tenant record no longer exists.'),
      );
    });

    test('throws AppException when tenant has no exit settlement records', () async {
      // Tenant exists but not exited
      await seedTenant(testTenant);
      await seedProperty(testProperty);

      final exception = await _testThrowsAppException(
        () => repository.recordPostExitSettlement(
          uid: testUid,
          tenant: testTenant,
          amountPaid: 1000,
          paymentMethod: PaymentMethod.UPI,
        ),
      );
      expect(
        exception,
        const AppException('Tenant has no exit settlement records.'),
      );
    });

    test('throws AppException when payment is zero or negative', () async {
      final exitedTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.EXITED,
        exitDetails: TenantExitDetails(
          exitedAt: DateTime(2026, 3, 15),
          advanceDeposit: 20000,
          pendingRent: 10000,
          pendingMaintenance: 500,
          pendingEb: 400,
          pendingOther: 0,
          deductions: const <Deduction>[],
          depositRefunded: 0,
          amountDueFromTenant: 10900,
          amountPaidByTenant: 0,
          handoverChecklist: <String>[],
        ),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(exitedTenant);
      await seedProperty(testProperty);

      final exception = await _testThrowsAppException(
        () => repository.recordPostExitSettlement(
          uid: testUid,
          tenant: exitedTenant,
          amountPaid: 0,
          paymentMethod: PaymentMethod.UPI,
        ),
      );
      expect(
        exception,
        const AppException('Settlement payment must be greater than zero.'),
      );
    });

    test('throws AppException when payment exceeds outstanding amount due', () async {
      final exitedTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: testUid,
        name: 'Ravi',
        phone: '9876543210',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.EXITED,
        exitDetails: TenantExitDetails(
          exitedAt: DateTime(2026, 3, 15),
          advanceDeposit: 20000,
          pendingRent: 10000,
          pendingMaintenance: 500,
          pendingEb: 400,
          pendingOther: 0,
          deductions: const <Deduction>[],
          depositRefunded: 0,
          amountDueFromTenant: 10900,
          amountPaidByTenant: 0,
          handoverChecklist: <String>[],
        ),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await seedTenant(exitedTenant);
      await seedProperty(testProperty);

      final exception = await _testThrowsAppException(
        () => repository.recordPostExitSettlement(
          uid: testUid,
          tenant: exitedTenant,
          amountPaid: 11000,
          paymentMethod: PaymentMethod.UPI,
        ),
      );
      expect(
        exception,
        const AppException(
          'The payment cannot exceed the outstanding settlement amount.',
        ),
      );
    });
  });
}
