import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/services/notification_service.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/models/report.dart';

void main() {
  test('records denied notification permission when either Android check fails',
      () {
    expect(
      NotificationService.permissionGranted(requested: true, enabled: false),
      isFalse,
    );
    expect(
      NotificationService.permissionGranted(requested: false, enabled: true),
      isFalse,
    );
  });

  test('allows notification permission when the platform grants it', () {
    expect(
      NotificationService.permissionGranted(requested: true, enabled: true),
      isTrue,
    );
    expect(
      NotificationService.permissionGranted(requested: null, enabled: null),
      isTrue,
    );
  });

  test('uses exact alarms when permission is available', () {
    expect(
      NotificationService.scheduleModeFor(exactAlarmsAllowed: true),
      AndroidScheduleMode.exactAllowWhileIdle,
    );
  });

  test('falls back to inexact alarms when exact permission is denied', () {
    expect(
      NotificationService.scheduleModeFor(exactAlarmsAllowed: false),
      AndroidScheduleMode.inexactAllowWhileIdle,
    );
  });

  test('tenant hasReminder is true when reminderDay > 0', () {
    final withReminder = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: 'u1',
      name: 'Test Tenant',
      phone: '9999999999',
      leaseStartDate: DateTime(2026, 1, 1),
      reminderDay: 5,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

    expect(withReminder.hasReminder, isTrue);
    expect(withReminder.reminderDay, 5);
  });

  test('tenant hasReminder is false when reminderDay is 0', () {
    final noReminder = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: 'u1',
      name: 'Test Tenant',
      phone: '9999999999',
      leaseStartDate: DateTime(2026, 1, 1),
      reminderDay: 0,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

    expect(noReminder.hasReminder, isFalse);
    expect(noReminder.reminderDay, 0);
  });

  test('TenantDue can be created with expected properties', () {
    final due = TenantDue(
      propertyId: 'p1',
      propertyName: 'Test Property',
      tenantId: 't1',
      tenantName: 'Test Tenant',
      dueAmount: 15000.0,
      expectedAmount: 20000.0,
      paidAmount: 5000.0,
      remainingBalance: 15000.0,
      phone: '9999999999',
      monthlyRent: 15000.0,
      duePeriods: ['2026-10', '2026-11'],
    );

    expect(due.tenantId, 't1');
    expect(due.tenantName, 'Test Tenant');
    expect(due.dueAmount, 15000.0);
    expect(due.progress, 0.25);
  });
}
