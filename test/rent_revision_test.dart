import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/rent_revision.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/services/due_calculator.dart';

void main() {
  group('Rent Revision', () {
    final now = DateTime(2026, 11, 15);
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

    test('due calculates original rent before revision month', () {
      // Tenant started Jan 2026, rent increased to 16000 from June 2026
      final tenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'John Doe',
        phone: '9876543210',
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 6, 1),
            newRent: 16000,
            newMaintenance: 1000,
            createdAt: DateTime(2026, 5, 15),
          ),
        ],
      );

      // Due for May 2026 - should use original 15000+1000 for Jan-May (5 months)
      final mayDue = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: const [],
        month: DateTime(2026, 5, 15),
      );

      expect(mayDue, isNotNull);
      // Jan-May: 5 months * 16000 = 80000
      expect(mayDue!.expectedAmount, 80000.0);
    });

    test('due calculates revised rent from revision month onwards', () {
      final tenant = Tenant(
        tenantId: 't2',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Jane Doe',
        phone: '9876543211',
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 6, 1),
            newRent: 16000,
            newMaintenance: 1100, // Also revised maintenance
            createdAt: DateTime(2026, 5, 15),
          ),
        ],
      );

      // Due for June 2026 - should use revised 16000+1100 from June onwards
      final juneDue = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: const [],
        month: DateTime(2026, 6, 15),
      );

      expect(juneDue, isNotNull);
      // Jan-May: 5 months * 16000 = 80000
      // June: 17100 (16000+1100)
      // Total = 97100
      expect(juneDue!.expectedAmount, 97100.0);
    });

    test('due aggregates correct amounts across revision boundary', () {
      final tenant = Tenant(
        tenantId: 't3',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Bob Smith',
        phone: '9876543212',
        leaseStartDate: DateTime(2026, 5, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 7, 1),
            newRent: 17000,
            newMaintenance: 1200,
            createdAt: DateTime(2026, 6, 10),
          ),
        ],
      );

      // Due for August 2026 - should have:
      // May-Jun at original (16000/month), Jul-Aug at revised (18200/month)
      final augDue = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: const [],
        month: DateTime(2026, 8, 15),
      );

      expect(augDue, isNotNull);
      // May-Jun: 2 * 16000 = 32000
      // Jul-Aug: 2 * 18200 = 36400
      // Total = 68400
      expect(augDue!.expectedAmount, 68400.0);
    });

    test('multiple revisions apply the latest effective one', () {
      final tenant = Tenant(
        tenantId: 't4',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Alice Brown',
        phone: '9876543213',
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 3, 1),
            newRent: 15500,
            newMaintenance: 1000,
            createdAt: DateTime(2026, 2, 1),
          ),
          RentRevision(
            effectiveFrom: DateTime(2026, 6, 1),
            newRent: 16500,
            newMaintenance: 1100,
            createdAt: DateTime(2026, 5, 1),
          ),
          RentRevision(
            effectiveFrom: DateTime(2026, 9, 1),
            newRent: 17500,
            newMaintenance: 1200,
            createdAt: DateTime(2026, 8, 1),
          ),
        ],
      );

      // Due for November 2026
      // Jan-Feb: 2 * 16000 = 32000 (original: 15000+1000)
      // Mar-May: 3 * 16500 = 49500 (15500+1000)
      // Jun-Aug: 3 * 17600 = 52800 (16500+1100)
      // Sep-Nov: 3 * 18700 = 56100 (17500+1200)
      // Total = 32000 + 49500 + 52800 + 56100 = 190400
      final novDue = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: const [],
        month: DateTime(2026, 11, 15),
      );

      expect(novDue, isNotNull);
      expect(novDue!.expectedAmount, 190400.0);
    });

    test('payment allocation works correctly with rent revisions', () {
      final tenant = Tenant(
        tenantId: 't5',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Charlie Davis',
        phone: '9876543214',
        leaseStartDate: DateTime(2026, 5, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 7, 1),
            newRent: 17000,
            newMaintenance: 1200,
            createdAt: DateTime(2026, 6, 10),
          ),
        ],
      );

      // Payment of 33000 made in July
      final payment = LedgerTransaction(
        transactionId: 'tx1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't5',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 33000,
        billingPeriod: '2026-07',
        recordedAt: DateTime(2026, 7, 15),
        createdBy: 'u1',
        createdAt: DateTime(2026, 7, 15),
      );

      // Due for November 2026 with payment
      // May-Jun: 2 * 16000 = 32000
      // Jul-Nov: 5 * 18200 = 91000
      // Total expected = 123000
      // Paid = 33000 (applied to July's due first: 18200)
      // Remaining due = 123000 - 33000 = 90000
      // But wait - July's due is 18200, payment of 33000 covers it and 14800 more
      // So due = 123000 - 33000 = 90000
      final novDue = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: [payment],
        month: DateTime(2026, 11, 15),
      );

      expect(novDue, isNotNull);
      expect(novDue!.dueAmount, 90000.0);
    });

    test('no revisions falls back to property base rent', () {
      final tenant = Tenant(
        tenantId: 't6',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'David Lee',
        phone: '9876543215',
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        // No rentRevisions
      );

      // Due for Nov 2026: 11 months * 16000 = 176000
      final due = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: const [],
        month: DateTime(2026, 11, 15),
      );

      expect(due, isNotNull);
      expect(due!.expectedAmount, 176000.0); // 11 months * 16000
    });
    
    test('revision in same month as payment applies correctly', () {
      // Tenant signs revised rent effective from the payment month
      final tenant = Tenant(
        tenantId: 't7',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Eve Martinez',
        phone: '9876543216',
        leaseStartDate: DateTime(2026, 6, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 6, 1), // Same as lease start
            newRent: 16000,
            newMaintenance: 1100,
            createdAt: DateTime(2026, 5, 20),
          ),
        ],
      );

      // Due for June 2026 - should use revised rate from the start
      final junDue = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: const [],
        month: DateTime(2026, 6, 15),
      );

      expect(junDue, isNotNull);
      expect(junDue!.expectedAmount, 17100.0); // 16000 + 1100
    });

    test('revision with maintenance only change', () {
      final tenant = Tenant(
        tenantId: 't8',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Frank Johnson',
        phone: '9876543217',
        leaseStartDate: DateTime(2026, 1, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 8, 1),
            newRent: 15000, // Back to original rent
            newMaintenance: 1500, // Maintenance increased
            createdAt: DateTime(2026, 7, 15),
          ),
        ],
      );

      // Due for October 2026
      // Jan-Jul: 7 * 16000 = 112000
      // Aug-Oct: 3 * 16500 = 49500 (15000+1500)
      // Total = 161500
      final octDue = DueCalculator.forTenant(
        tenant: tenant,
        property: property,
        transactions: const [],
        month: DateTime(2026, 10, 15),
      );

      expect(octDue, isNotNull);
      expect(octDue!.expectedAmount, 161500.0);
    });
  });
}
