import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/recurring_transaction_template.dart';
import 'package:rentledger/core/utils/json_utils.dart';

void main() {
  final id = 'template-1';
  final ownerId = 'owner-1';
  final propertyId = 'property-1';
  final tenantId = 'tenant-1';
  final type = TransactionType.RENT_PAYMENT;
  final category = TransactionCategory.INCOME;
  final amount = 15000.00;
  final frequency = TransactionFrequency.MONTHLY;
  final startDate = DateTime(2026, 1, 1);
  final nextRunDate = DateTime(2026, 2, 1);

  final template = RecurringTransactionTemplate(
    id: id,
    ownerId: ownerId,
    propertyId: propertyId,
    tenantId: tenantId,
    type: type,
    category: category,
    amount: amount,
    frequency: frequency,
    startDate: startDate,
    nextRunDate: nextRunDate,
    active: true,
  );

  test('default constructor values', () {
    final minimal = RecurringTransactionTemplate(
      id: 'min-id',
      ownerId: 'owner-min',
      type: TransactionType.RENT_PAYMENT,
      category: TransactionCategory.INCOME,
      amount: 0.0,
      startDate: DateTime(2026, 6, 1),
    );
    expect(minimal.id, 'min-id');
    expect(minimal.ownerId, 'owner-min');
    expect(minimal.propertyId, isNull);
    expect(minimal.tenantId, isNull);
    expect(minimal.type, TransactionType.RENT_PAYMENT);
    expect(minimal.category, TransactionCategory.INCOME);
    expect(minimal.amount, 0.0);
    expect(minimal.frequency, TransactionFrequency.MONTHLY);
    expect(minimal.startDate, isNotNull);
    expect(minimal.nextRunDate, isNull);
    expect(minimal.active, true);
  });

  test('full constructor with all fields', () {
    expect(template.id, id);
    expect(template.ownerId, ownerId);
    expect(template.propertyId, propertyId);
    expect(template.tenantId, tenantId);
    expect(template.type, type);
    expect(template.category, category);
    expect(template.amount, amount);
    expect(template.frequency, frequency);
    expect(template.startDate, startDate);
    expect(template.nextRunDate, nextRunDate);
    expect(template.active, true);
  });

  test('fromJson with complete data', () {
    final json = <String, dynamic>{
      'id': id,
      'ownerId': ownerId,
      'propertyId': propertyId,
      'tenantId': tenantId,
      'type': type.name,
      'category': category.name,
      'amount': amount,
      'frequency': frequency.name,
      'startDate': JsonUtils.fromDateTime(startDate),
      'nextRunDate': JsonUtils.fromDateTime(nextRunDate),
      'active': true,
    };

    final parsed = RecurringTransactionTemplate.fromJson(json);
    expect(parsed.id, id);
    expect(parsed.ownerId, ownerId);
    expect(parsed.propertyId, propertyId);
    expect(parsed.tenantId, tenantId);
    expect(parsed.type, type);
    expect(parsed.category, category);
    expect(parsed.amount, amount);
    expect(parsed.frequency, frequency);
    expect(parsed.startDate, startDate);
    expect(parsed.nextRunDate, nextRunDate);
    expect(parsed.active, true);
  });

  test('fromJson tolerates missing optional fields', () {
    final json = <String, dynamic>{
      'id': 'min-id',
      'ownerId': 'owner-min',
      'type': 'RENT_PAYMENT',
      'category': 'INCOME',
      'amount': 1000,
      'frequency': 'MONTHLY',
      'startDate': JsonUtils.fromDateTime(DateTime.now()),
      'active': true,
      // Missing: propertyId, tenantId, nextRunDate
    };

    final parsed = RecurringTransactionTemplate.fromJson(json);
    expect(parsed.id, 'min-id');
    expect(parsed.ownerId, 'owner-min');
    expect(parsed.propertyId, isNull);
    expect(parsed.tenantId, isNull);
    expect(parsed.type, TransactionType.RENT_PAYMENT);
    expect(parsed.category, TransactionCategory.INCOME);
    expect(parsed.amount, 1000.0);
    expect(parsed.frequency, TransactionFrequency.MONTHLY);
    expect(parsed.startDate, isNotNull);
    expect(parsed.nextRunDate, isNull);
    expect(parsed.active, true);
  });

  test('toJson round-trips through JSON', () {
    final json = template.toJson();
    final restored = RecurringTransactionTemplate.fromJson(json);
    expect(restored.id, template.id);
    expect(restored.ownerId, template.ownerId);
    expect(restored.propertyId, template.propertyId);
    expect(restored.tenantId, template.tenantId);
    expect(restored.type, template.type);
    expect(restored.category, template.category);
    expect(restored.amount, template.amount);
    expect(restored.frequency, template.frequency);
    expect(restored.startDate, template.startDate);
    expect(restored.nextRunDate, template.nextRunDate);
    expect(restored.active, template.active);
  });

  test('copyWith updates specific fields', () {
    final updated = template.copyWith(
      amount: 16000.00,
      active: false,
    );
    expect(updated.amount, 16000.00);
    expect(updated.active, false);
    expect(updated.id, template.id);
    expect(updated.ownerId, template.ownerId);
    expect(updated.propertyId, template.propertyId);
    expect(updated.tenantId, template.tenantId);
    expect(updated.type, template.type);
    expect(updated.category, template.category);
    expect(updated.frequency, template.frequency);
    expect(updated.startDate, template.startDate);
    expect(updated.nextRunDate, template.nextRunDate);
  });

  test('copyWith preserves unchanged fields', () {
    final updated = template.copyWith(active: false);
    expect(updated.id, template.id);
    expect(updated.ownerId, template.ownerId);
    expect(updated.propertyId, template.propertyId);
    expect(updated.tenantId, template.tenantId);
    expect(updated.type, template.type);
    expect(updated.category, template.category);
    expect(updated.amount, template.amount);
    expect(updated.frequency, template.frequency);
    expect(updated.startDate, template.startDate);
    expect(updated.nextRunDate, template.nextRunDate);
  });

  test('equality with same id', () {
    final copy = RecurringTransactionTemplate(
      id: id,
      ownerId: ownerId,
      propertyId: propertyId,
      tenantId: tenantId,
      type: type,
      category: category,
      amount: amount,
      frequency: frequency,
      startDate: startDate,
      nextRunDate: nextRunDate,
      active: true,
    );
    expect(template, equals(copy));
  });

  test('equality with different id', () {
    final other = template.copyWith(id: 'different-id');
    expect(template, isNot(equals(other)));
  });

  test('equality with different ownerId', () {
    final other = template.copyWith(ownerId: 'other-owner');
    expect(template, isNot(equals(other)));
  });

  test('equality with different type', () {
    final other = template.copyWith(type: TransactionType.MAINTENANCE_FEE);
    expect(template, isNot(equals(other)));
  });

  test('equality with different amount', () {
    final other = template.copyWith(amount: 20000.00);
    expect(template, isNot(equals(other)));
  });

  test('equality with different frequency', () {
    final other = template.copyWith(frequency: TransactionFrequency.QUARTERLY);
    expect(template, isNot(equals(other)));
  });

  test('equality with different startDate', () {
    final otherStart = DateTime(2027, 1, 1);
    final other = template.copyWith(startDate: otherStart);
    expect(template, isNot(equals(other)));
  });

  test('equality with different nextRunDate', () {
    final otherNext = DateTime(2026, 3, 1);
    final other = template.copyWith(nextRunDate: otherNext);
    expect(template, isNot(equals(other)));
  });

  test('equality with different active', () {
    final other = template.copyWith(active: false);
    expect(template, isNot(equals(other)));
  });

  test('hashCode consistency with equality', () {
    final copy = RecurringTransactionTemplate(
      id: id,
      ownerId: ownerId,
      propertyId: propertyId,
      tenantId: tenantId,
      type: type,
      category: category,
      amount: amount,
      frequency: frequency,
      startDate: startDate,
      nextRunDate: nextRunDate,
      active: true,
    );
    expect(template.hashCode, equals(copy.hashCode));
  });

  test('hashCode differs with different id', () {
    final other = template.copyWith(id: 'other-id');
    expect(template.hashCode, isNot(equals(other.hashCode)));
  });

  test('toString contains key fields', () {
    final stringRep = template.toString();
    expect(stringRep, contains(id));
    expect(stringRep, contains(type.name));
    expect(stringRep, contains('\$15000.00'));
  });
}
