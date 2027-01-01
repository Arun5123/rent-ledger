import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/recurring_transaction_template.dart';
import 'package:rentledger/domain/services/recurring_transaction_scheduler.dart';
import 'package:rentledger/core/utils/json_utils.dart';

void main() {
  group('RecurringTransactionScheduler', () {
    // Test data
    final startDate = DateTime(2026, 1, 15);
    final ownerId = 'owner-1';
    
    RecurringTransactionTemplate makeTemplate({
      required TransactionFrequency frequency,
      DateTime? startDate,
      DateTime? nextRunDate,
      bool active = true,
    }) {
      return RecurringTransactionTemplate(
        id: 'template-1',
        ownerId: ownerId,
        propertyId: 'property-1',
        tenantId: 'tenant-1',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000.00,
        frequency: frequency,
        startDate: startDate ?? DateTime(2026, 1, 15),
        nextRunDate: nextRunDate,
        active: active,
      );
    }

    group('computeNextRunDate', () {
      test('monthly: advances by 1 month from startDate', () {
        final template = makeTemplate(frequency: TransactionFrequency.MONTHLY);
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2026, 2, 15));
      });

      test('quarterly: advances by 3 months from startDate', () {
        final template = makeTemplate(frequency: TransactionFrequency.QUARTERLY);
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2026, 4, 15));
      });

      test('yearly: advances by 12 months from startDate', () {
        final template = makeTemplate(frequency: TransactionFrequency.YEARLY);
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2027, 1, 15));
      });

      test('monthly: month-end clamping (Jan 31 -> Feb 28)', () {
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

      test('monthly: month-end clamping leap year (Jan 31 -> Feb 29)', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          startDate: DateTime(2024, 1, 31), // 2024 is leap year
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2024, 2, 29));
      });

      test('quarterly: month-end clamping (Oct 31 -> Jan 31)', () {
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

      test('quarterly: month-end clamping (Nov 30 -> Feb 28)', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.QUARTERLY,
          startDate: DateTime(2026, 11, 30),
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2027, 2, 28));
      });

      test('yearly: month-end clamping (Feb 29 -> Feb 28 next year)', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.YEARLY,
          startDate: DateTime(2024, 2, 29), // leap year
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2025, 2, 28));
      });

      test('returns date strictly after fromDate', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          nextRunDate: DateTime(2026, 3, 15),
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          DateTime(2026, 3, 15),
        );
        expect(next, DateTime(2026, 4, 15));
      });

      test('skips to next period if fromDate is in the future', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          nextRunDate: DateTime(2026, 3, 15),
        );
        // fromDate is 2026-05-01, pattern is 15th of each month
        // Next after 2026-05-01 is 2026-05-15
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          DateTime(2026, 5, 1),
        );
        expect(next, DateTime(2026, 5, 15));
      });

      test('returns null if template is not active', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          active: false,
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, isNull);
      });

      test('returns null if fromDate is before startDate', () {
        final template = makeTemplate(frequency: TransactionFrequency.MONTHLY);
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          DateTime(2025, 12, 31),
        );
        expect(next, isNull);
      });
    });

    group('advanceNextRunDate', () {
      test('uses nextRunDate when present', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          nextRunDate: DateTime(2026, 3, 15),
        );
        final next = RecurringTransactionScheduler.advanceNextRunDate(template);
        expect(next, DateTime(2026, 4, 15));
      });

      test('uses startDate when nextRunDate is null', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          nextRunDate: null,
        );
        final next = RecurringTransactionScheduler.advanceNextRunDate(template);
        expect(next, DateTime(2026, 2, 15));
      });

      test('applies month-end clamping', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          startDate: DateTime(2026, 1, 31),
          nextRunDate: null,
        );
        final next = RecurringTransactionScheduler.advanceNextRunDate(template);
        expect(next, DateTime(2026, 2, 28));
      });

      test('returns null if template is not active', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          active: false,
        );
        final next = RecurringTransactionScheduler.advanceNextRunDate(template);
        expect(next, isNull);
      });
    });

    group('edge cases', () {
      test('monthly: day 30 in months with 31 days', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          startDate: DateTime(2026, 4, 30), // April has 30 days
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2026, 5, 30)); // May has 31, keep 30
      });

      test('monthly: day 31 in months with 30 days', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          startDate: DateTime(2026, 5, 31), // May has 31 days
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2026, 6, 30)); // June has 30, clamp
      });

      test('quarterly: crosses year boundary', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.QUARTERLY,
          startDate: DateTime(2026, 11, 15),
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2027, 2, 15));
      });

      test('yearly: crosses year boundary', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.YEARLY,
          startDate: DateTime(2026, 12, 15),
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2027, 12, 15));
      });

      test('preserves time components', () {
        final template = makeTemplate(
          frequency: TransactionFrequency.MONTHLY,
          startDate: DateTime(2026, 1, 15, 14, 30, 45),
        );
        final next = RecurringTransactionScheduler.computeNextRunDate(
          template,
          template.startDate,
        );
        expect(next, DateTime(2026, 2, 15, 14, 30, 45));
      });
    });
  });
}
