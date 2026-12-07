import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';

void main() {
  final recordedAt = DateTime(2026, 12, 1);

  LedgerTransaction transaction({bool reversal = false}) => LedgerTransaction(
        transactionId: reversal ? 'reversal-1' : 'rent-1',
        propertyId: 'property-1',
        ownerId: 'owner-1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000,
        billingPeriod: '2026-12',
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

  test('copyWith cannot turn an ordinary transaction into an audit record', () {
    final edited = transaction().copyWith(amount: 16000);

    expect(edited.isReversal, isFalse);
    expect(edited.reversesTransactionId, isNull);
    expect(edited.reversalReason, isNull);
  });
}
