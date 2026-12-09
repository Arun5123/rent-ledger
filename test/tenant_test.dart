import 'package:rentledger/domain/models/rent_revision.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/tenant.dart';

void main() {
  group('Tenant model', () {
    final tenant = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: 'u1',
      name: 'Ravi Kumar',
      phone: '9876543210',
      email: 'ravi@example.com',
      advanceDepositAmount: 50000,
      leaseStartDate: DateTime(2026, 1, 1),
      status: TenantStatus.ACTIVE,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

    test('updates name, phone and email via copyWith', () {
      final updated = tenant.copyWith(
        name: 'Ravi K.',
        phone: '9123456789',
        email: 'ravi.k@example.com',
      );

      expect(updated.name, 'Ravi K.');
      expect(updated.phone, '9123456789');
      expect(updated.email, 'ravi.k@example.com');
      expect(updated.tenantId, 't1');
      expect(updated.propertyId, 'p1');
    });

    test('can clear email with clearEmail flag', () {
      final updated = tenant.copyWith(
        clearEmail: true,
      );

      expect(updated.email, isNull);
      expect(updated.name, 'Ravi Kumar');
      expect(updated.phone, '9876543210');
    });

    test('can clear leaseEndDate and overrides with clear flags', () {
      final withEndDate = tenant.copyWith(
        leaseEndDate: DateTime(2026, 12, 31),
        rentOverride: 12000,
        maintenanceOverride: 600,
      );

      expect(withEndDate.leaseEndDate, isNotNull);
      expect(withEndDate.rentOverride, 12000);
      expect(withEndDate.maintenanceOverride, 600);

      final cleared = withEndDate.copyWith(
        clearLeaseEndDate: true,
        clearRentOverride: true,
        clearMaintenanceOverride: true,
      );

      expect(cleared.leaseEndDate, isNull);
      expect(cleared.rentOverride, isNull);
      expect(cleared.maintenanceOverride, isNull);
    });

    test('supports tenant documents and backward compatibility with idProofUrl', () {
      final jsonLegacy = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi Kumar',
        'phone': '9876543210',
        'idProofUrl': 'https://res.cloudinary.com/demo/image/upload/id.jpg',
        'advanceDepositAmount': 50000,
        'leaseStartDate': '2026-01-01T00:00:00.000',
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00.000',
      };

      final parsed = Tenant.fromJson('t1', jsonLegacy);
      expect(parsed.documents.length, 1);
      expect(parsed.documents.first.url,
          'https://res.cloudinary.com/demo/image/upload/id.jpg');
      expect(parsed.documents.first.name, 'ID Proof');

      final withNewDoc = parsed.copyWith(
        documents: [
          ...parsed.documents,
          TenantDocument(
            id: 'doc2',
            name: 'Rental Agreement',
            url: 'https://res.cloudinary.com/demo/image/upload/agreement.jpg',
            uploadedAt: DateTime(2026, 1, 2),
          ),
        ],
      );

      expect(withNewDoc.documents.length, 2);
      expect(withNewDoc.documents.last.name, 'Rental Agreement');

      final exportedJson = withNewDoc.toJson();
      expect(exportedJson['documents'], isA<List>());
      expect((exportedJson['documents'] as List).length, 2);
    });

    test('fromJson tolerates missing optional fields (read-side migration)', () {
      final legacy = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi',
        'phone': '9999999999',
        'advanceDepositAmount': 10000,
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00.000',
      };

      final parsed = Tenant.fromJson('t1', legacy);

      expect(parsed.name, 'Ravi');
      expect(parsed.email, isNull);
      expect(parsed.rentOverride, isNull);
      expect(parsed.maintenanceOverride, isNull);
      expect(parsed.leaseEndDate, isNull);
      expect(parsed.documents, isEmpty);
      expect(parsed.advanceDepositAmount, 10000);
      expect(parsed.status, TenantStatus.ACTIVE);
      expect(parsed.reminderDay, 0);
    });

    test('fromJson handles missing rentRevisions and ratePerUnitOverride gracefully', () {
      // Simulate an older database record without rentRevisions and ratePerUnitOverride
      final legacy = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi',
        'phone': '9999999999',
        'advanceDepositAmount': 10000,
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00.000',
        // Missing: rentRevisions
        // Missing: ratePerUnitOverride
        // Missing: leaseStartDate
      };

      final parsed = Tenant.fromJson('t1', legacy);

      expect(parsed.rentRevisions, isEmpty);
      expect(parsed.ratePerUnitOverride, isNull);
      expect(parsed.leaseStartDate, isNotNull); // Should fall back to createdAt
    });

    test('fromJson handles null rentRevisions and ratePerUnitOverride explicitly', () {
      final legacy = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi',
        'phone': '9999999999',
        'advanceDepositAmount': 10000,
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00.000',
        'rentRevisions': null,
        'ratePerUnitOverride': null,
      };

      final parsed = Tenant.fromJson('t1', legacy);

      expect(parsed.rentRevisions, isEmpty);
      expect(parsed.ratePerUnitOverride, isNull);
    });

    test('fromJson tolerates unknown enum name (read-side migration)', () {
      final legacy = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi',
        'phone': '9999999999',
        'advanceDepositAmount': 10000,
        'status': 'FUTURE_STATUS_THAT_DOES_NOT_EXIST',
        'createdAt': '2026-01-01T00:00:00.000',
      };

      final parsed = Tenant.fromJson('t1', legacy);
      expect(parsed.status, TenantStatus.ACTIVE);
    });

    test('reminderDay defaults to 0 (reminders disabled)', () {
      final tenantDefault = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      expect(tenantDefault.reminderDay, 0);
      expect(tenantDefault.hasReminder, isFalse);
    });

    test('reminderDay can be set via constructor', () {
      final tenantWithReminder = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        reminderDay: 5,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      expect(tenantWithReminder.reminderDay, 5);
      expect(tenantWithReminder.hasReminder, isTrue);
    });

    test('can update reminderDay via copyWith', () {
      final updated = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ).copyWith(reminderDay: 15);

      expect(updated.reminderDay, 15);
      expect(updated.hasReminder, isTrue);
    });

    test('can disable reminder via copyWith with reminderDay: 0', () {
      final tenantWithReminder = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        reminderDay: 10,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final disabled = tenantWithReminder.copyWith(reminderDay: 0);

      expect(disabled.reminderDay, 0);
      expect(disabled.hasReminder, isFalse);
    });

    test('fromJson parses reminderDay from json', () {
      final jsonWithReminder = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi',
        'phone': '9999999999',
        'reminderDay': 30,
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00.000',
      };

      final parsed = Tenant.fromJson('t1', jsonWithReminder);
      expect(parsed.reminderDay, 30);
      expect(parsed.hasReminder, isTrue);
    });

    test('toJson includes reminderDay', () {
      final tenantWithReminder = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        reminderDay: 5,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final json = tenantWithReminder.toJson();

      expect(json['reminderDay'], 5);
    });

    test('can update ratePerUnitOverride via copyWith', () {
      final tenantWithRate = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final updated = tenantWithRate.copyWith(ratePerUnitOverride: 8.50);
      expect(updated.ratePerUnitOverride, 8.50);
      expect(updated.rentOverride, isNull);
    });

    test('can clear ratePerUnitOverride via clearRatePerUnitOverride flag', () {
      final tenantWithRate = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        ratePerUnitOverride: 5.0,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final cleared = tenantWithRate.copyWith(clearRatePerUnitOverride: true);
      expect(cleared.ratePerUnitOverride, isNull);
    });

    test('can update rentRevisions via copyWith', () {
      final tenantWithRevisions = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final newRevisions = [
        RentRevision(
          effectiveFrom: DateTime(2026, 6, 1),
          newRent: 17000,
          newMaintenance: 1200,
          createdAt: DateTime(2026, 5, 1),
        ),
      ];

      final updated = tenantWithRevisions.copyWith(rentRevisions: newRevisions);
      expect(updated.rentRevisions.length, 1);
      expect(updated.rentRevisions.first.newRent, 17000);
    });

    test('copyWith prefers provided value over current value', () {
      final tenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        rentOverride: 10000,
        maintenanceOverride: 500,
        ratePerUnitOverride: 5.0,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final updated = tenant.copyWith(
        rentOverride: 12000,
        maintenanceOverride: 600,
        ratePerUnitOverride: 6.0,
      );

      expect(updated.rentOverride, 12000);
      expect(updated.maintenanceOverride, 600);
      expect(updated.ratePerUnitOverride, 6.0);
    });

    test('copyWith handles rentRevisions empty list correctly', () {
      final tenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi',
        phone: '9999999999',
        leaseStartDate: DateTime(2026, 1, 1),
        rentRevisions: [
          RentRevision(
            effectiveFrom: DateTime(2026, 6, 1),
            newRent: 17000,
            newMaintenance: 1200,
            createdAt: DateTime(2026, 5, 1),
          ),
        ],
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      final cleared = tenant.copyWith(rentRevisions: []);
      expect(cleared.rentRevisions, isEmpty);
    });

    test('fromJson parses ratePerUnitOverride as double', () {
      final jsonWithRate = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi',
        'phone': '9999999999',
        'advanceDepositAmount': 10000,
        'ratePerUnitOverride': 7.5,
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00.000',
      };

      final parsed = Tenant.fromJson('t1', jsonWithRate);
      expect(parsed.ratePerUnitOverride, 7.5);
    });

    test('fromJson parses ratePerUnitOverride as integer', () {
      final jsonWithRate = {
        'tenantId': 't1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'name': 'Ravi',
        'phone': '9999999999',
        'advanceDepositAmount': 10000,
        'ratePerUnitOverride': 8,
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00.000',
      };

      final parsed = Tenant.fromJson('t1', jsonWithRate);
      expect(parsed.ratePerUnitOverride, 8.0);
    });
  });
}
