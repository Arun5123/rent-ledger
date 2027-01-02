import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/recurring_transaction_template.dart';
import 'package:rentledger/domain/services/recurring_transaction_service.dart';
import 'package:rentledger/domain/services/recurring_transaction_scheduler.dart';

void main() {
  group('RecurringTransactionService', () {
    final ownerId = 'owner-1';
    
    RecurringTransactionTemplate makeTemplate({
      required TransactionFrequency frequency,
      DateTime? startDate,
      DateTime? nextRunDate,
      bool active = true,
      String? tenantId,
      String? propertyId,
    }) {
      return RecurringTransactionTemplate(
        id: 'template-1',
        ownerId: ownerId,
        propertyId: propertyId,
        tenantId: tenantId,
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000.00,
        frequency: frequency,
        startDate: startDate ?? DateTime(2026, 1, 15),
        nextRunDate: nextRunDate,
        active: active,
      );
    }

    test('validateAndGetTemplate: active template with no nextRunDate before startDate', () {
      final template = makeTemplate(frequency: TransactionFrequency.MONTHLY);
      final result = RecurringTransactionService.validateAndGetTemplate(
        template,
        DateTime(2025, 12, 31),
      );
      expect(result, isNull);
    });

    test('validateAndGetTemplate: active template with no nextRunDate after startDate', () {
      final template = makeTemplate(frequency: TransactionFrequency.MONTHLY);
      final result = RecurringTransactionService.validateAndGetTemplate(
        template,
        DateTime(2026, 1, 15),
      );
      expect(result, isNotNull);
      expect(result!.id, 'template-1');
    });

    test('validateAndGetTemplate: active template with nextRunDate reached', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: DateTime(2026, 2, 15),
      );
      final result = RecurringTransactionService.validateAndGetTemplate(
        template,
        DateTime(2026, 2, 15),
      );
      expect(result, isNotNull);
    });

    test('validateAndGetTemplate: inactive template returns null', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        active: false,
      );
      final result = RecurringTransactionService.validateAndGetTemplate(
        template,
        DateTime(2026, 2, 15),
      );
      expect(result, isNull);
    });

    test('generateTransaction: creates transaction with correct fields', () {
      final template = makeTemplate(frequency: TransactionFrequency.MONTHLY);
      final currentDate = DateTime(2026, 2, 15);
      
      final transaction = RecurringTransactionService.generateTransaction(
        template,
        currentDate,
      );

      expect(transaction.type, TransactionType.RENT_PAYMENT);
      expect(transaction.category, TransactionCategory.INCOME);
      expect(transaction.amount, 15000.00);
      expect(transaction.billingPeriod, '2026-02');
      expect(transaction.paymentMethod, PaymentMethod.CASH);
      expect(transaction.periodStart, DateTime(2026, 2, 1));
      expect(transaction.periodEnd, DateTime(2026, 2, 28));
      expect(transaction.transactionId, contains('template-1'));
      expect(transaction.recordedAt, equals(currentDate));
      expect(transaction.createdAt, equals(currentDate));
    });

    test('generateTransaction: with custom transactionId', () {
      final template = makeTemplate(frequency: TransactionFrequency.MONTHLY);
      final currentDate = DateTime(2026, 2, 15);
      
      final transaction = RecurringTransactionService.generateTransaction(
        template,
        currentDate,
        generatedTransactionId: 'custom-id-123',
      );

      expect(transaction.transactionId, 'custom-id-123');
    });

    test('isDueForGeneration: template due when nextRunDate reached', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: DateTime(2026, 2, 15),
      );
      expect(
        RecurringTransactionService.isDueForGeneration(template, DateTime(2026, 2, 15)),
        isTrue,
      );
    });

    test('isDueForGeneration: template not due before nextRunDate', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: DateTime(2026, 3, 15),
      );
      expect(
        RecurringTransactionService.isDueForGeneration(template, DateTime(2026, 2, 15)),
        isFalse,
      );
    });

    test('isDueForGeneration: template not due when inactive', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        active: false,
      );
      expect(
        RecurringTransactionService.isDueForGeneration(template, DateTime(2026, 2, 15)),
        isFalse,
      );
    });

    test('getEffectiveGenerationDate: returns nextRunDate when due', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: DateTime(2026, 2, 15),
      );
      final date = RecurringTransactionService.getEffectiveGenerationDate(
        template,
        DateTime(2026, 2, 15),
      );
      expect(date, DateTime(2026, 2, 15));
    });

    test('getEffectiveGenerationDate: returns startDate when no nextRunDate and due', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: null,
      );
      final date = RecurringTransactionService.getEffectiveGenerationDate(
        template,
        DateTime(2026, 1, 15),
      );
      expect(date, DateTime(2026, 1, 15));
    });

    test('getEffectiveGenerationDate: returns null when not due', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: DateTime(2026, 3, 15),
      );
      final date = RecurringTransactionService.getEffectiveGenerationDate(
        template,
        DateTime(2026, 2, 15),
      );
      expect(date, isNull);
    });

    test('tryGenerateTransaction: returns null when not due', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: DateTime(2026, 3, 15),
      );
      final result = RecurringTransactionService.tryGenerateTransaction(
        template,
        DateTime(2026, 2, 15),
      );
      expect(result, isNull);
    });

    test('tryGenerateTransaction: returns transaction when due', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        nextRunDate: DateTime(2026, 2, 15),
      );
      final result = RecurringTransactionService.tryGenerateTransaction(
        template,
        DateTime(2026, 2, 15),
      );
      expect(result, isNotNull);
      expect(result!.type, TransactionType.RENT_PAYMENT);
      expect(result.amount, 15000.00);
    });

    test('monthly frequency via scheduler month-end clamping', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.MONTHLY,
        startDate: DateTime(2026, 1, 31),
      );
      final next = RecurringTransactionScheduler.computeNextRunDate(
        template,
        template.startDate,
      );
      expect(next, DateTime(2026, 2, 28));
    });

    test('quarterly frequency advancement', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.QUARTERLY,
        startDate: DateTime(2026, 10, 31),
      );
      final next = RecurringTransactionScheduler.computeNextRunDate(
        template,
        template.startDate,
      );
      expect(next, DateTime(2027, 1, 31));
    });

    test('yearly frequency advancement', () {
      final template = makeTemplate(
        frequency: TransactionFrequency.YEARLY,
        startDate: DateTime(2024, 2, 29),
      );
      final next = RecurringTransactionScheduler.computeNextRunDate(
        template,
        template.startDate,
      );
      expect(next, DateTime(2025, 2, 28));
    });
  });
}
