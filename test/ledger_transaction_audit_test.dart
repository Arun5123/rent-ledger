import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';

void main() {
  final recordedAt = DateTime(2026, 12, 1);
  final periodStart = DateTime(2026, 12, 1);
  final periodEnd = DateTime(2026, 12, 31, 23, 59, 59);

  LedgerTransaction transaction({bool reversal = false}) => LedgerTransaction(
        transactionId: reversal ? 'reversal-1' : 'rent-1',
        propertyId: 'property-1',
        ownerId: 'owner-1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000,
        billingPeriod: '2026-12',
        periodStart: periodStart,
        periodEnd: periodEnd,
        recordedAt: recordedAt,
        createdBy: 'owner-1',
        createdAt: recordedAt,
        isReversal: reversal,
        reversesTransactionId: reversal ? 'rent-1' : null,
        reversalReason: reversal ? 'deleted' : null,
      );

  test('reversal metadata round-trips and negates ledger contribution', () {
    final reversal = transaction(reversal: true);

    final restored = LedgerTransaction.fromJson(
      reversal.transactionId,
      reversal.toJson(),
    );

    expect(restored.isReversal, isTrue);
    expect(restored.reversesTransactionId, 'rent-1');
    expect(restored.reversalReason, 'deleted');
    expect(restored.ledgerAmount, -15000);
  });

  test('ordinary transactions retain their positive ledger contribution', () {
    expect(transaction().ledgerAmount, 15000);
  });

  test('date range fields round-trip through JSON', () {
    final txn = transaction();

    final restored = LedgerTransaction.fromJson(
      txn.transactionId,
      txn.toJson(),
    );

    expect(restored.periodStart, DateTime(2026, 12, 1));
    expect(restored.periodEnd, DateTime(2026, 12, 31, 23, 59, 59));
  });

  test('missing date range fields are null after deserialization', () {
    final txn = transaction();
    final json = txn.toJson()..remove('periodStart')..remove('periodEnd');

    final restored = LedgerTransaction.fromJson(txn.transactionId, json);

    expect(restored.periodStart, isNull);
    expect(restored.periodEnd, isNull);
  });

  test('copyWith cannot turn an ordinary transaction into an audit record', () {
    final edited = transaction().copyWith(amount: 16000);

    expect(edited.isReversal, isFalse);
    expect(edited.reversesTransactionId, isNull);
    expect(edited.reversalReason, isNull);
  });

  test('periodStart and periodEnd round-trip through JSON', () {
    final original = transaction();

    final restored = LedgerTransaction.fromJson(
      original.transactionId,
      original.toJson(),
    );

    expect(restored.periodStart, periodStart);
    expect(restored.periodEnd, periodEnd);
  });

  test('periodStart and periodEnd are null when missing from JSON', () {
    final json = <String, dynamic>{
      'transactionId': 'rent-1',
      'propertyId': 'property-1',
      'ownerId': 'owner-1',
      'type': 'RENT_PAYMENT',
      'category': 'INCOME',
      'amount': 15000,
      'paymentMethod': 'CASH',
      'billingPeriod': '2026-12',
      'recordedAt': recordedAt.toIso8601String(),
      'createdBy': 'owner-1',
      'createdAt': recordedAt.toIso8601String(),
    };

    final restored = LedgerTransaction.fromJson('rent-1', json);

    expect(restored.periodStart, isNull);
    expect(restored.periodEnd, isNull);
  });

  test('copyWith preserves periodStart and periodEnd', () {
    final edited = transaction().copyWith(amount: 16000);

    expect(edited.periodStart, periodStart);
    expect(edited.periodEnd, periodEnd);
  });
}
