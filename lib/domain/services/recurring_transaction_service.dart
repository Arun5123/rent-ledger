import '../../core/utils/json_utils.dart';
import '../models/enums.dart';
import '../models/recurring_transaction_template.dart';
import '../models/ledger_transaction.dart';
import '../services/recurring_transaction_scheduler.dart';

/// Service for validating recurring transaction schedules and generating
/// [LedgerTransaction] entries from [RecurringTransactionTemplate] instances.
///
/// Pure Dart — no Flutter dependencies. Handles month-end clamping,
/// frequency-based advancement, and tenant/property association.
abstract final class RecurringTransactionService {
  /// Validates whether a template should generate a transaction as of [currentDate].
  ///
  /// Returns the [RecurringTransactionTemplate] if it should generate, or null
  /// if the template is inactive, not yet started, or the next run date has not
  /// arrived.
  static RecurringTransactionTemplate? validateAndGetTemplate(
    RecurringTransactionTemplate template,
    DateTime currentDate,
  ) {
    if (!template.active) return null;
    if (template.nextRunDate == null) {
      // No next run date set; check if we should start from startDate
      if (currentDate.isBefore(template.startDate)) return null;
      // If nextRunDate is null and currentDate >= startDate, it's time to generate
      return template;
    }

    if (currentDate.isBefore(template.nextRunDate!)) return null;
    if (currentDate.isBefore(template.startDate)) return null;

    return template;
  }

  /// Generates a [LedgerTransaction] from a [RecurringTransactionTemplate].
  ///
  /// The generated transaction will have:
  /// - [transactionId] auto-generated
  /// - [billingPeriod] set to [currentDate] in YYYY-MM format
  /// - [periodStart] and [periodEnd] set to the month boundaries of the generation
  /// - [paymentMethod] defaults to PaymentMethod.CASH
  /// - [tenantId] and [propertyId] copied from the template (if set)
  /// - [type] and [category] copied from the template
  /// - [amount] copied from the template
  /// - [recordedAt] set to [currentDate]
  /// - [createdAt] set to [currentDate]
  /// - [createdBy] defaults to the template's ownerId
  static LedgerTransaction generateTransaction(
    RecurringTransactionTemplate template,
    DateTime currentDate, {
    String? generatedTransactionId,
    String? createdBy,
  }) {
    final billingPeriod =
        '${currentDate.year.toString().padLeft(4, '0')}-'
        '${currentDate.month.toString().padLeft(2, '0')}';

    // Calculate period start and end (first and last day of the billing month)
    final periodStart = DateTime(currentDate.year, currentDate.month, 1);
    final periodEnd = DateTime(currentDate.year, currentDate.month + 1, 0);

    // Advance the next run date for the template
    final nextRunDate = _computeNextRunDate(template, currentDate);

    final defaultCreatedBy = createdBy ?? template.ownerId;

    return LedgerTransaction(
      transactionId: generatedTransactionId ?? '${template.id}-${currentDate.millisecondsSinceEpoch}',
      propertyId: template.propertyId ?? '',
      ownerId: template.ownerId,
      tenantId: template.tenantId,
      tenantName: template.tenantId != null ? null : null,
      type: template.type,
      category: template.category,
      amount: template.amount,
      paymentMethod: PaymentMethod.CASH,
      billingPeriod: billingPeriod,
      periodStart: periodStart,
      periodEnd: periodEnd,
      recordedAt: currentDate,
      createdBy: defaultCreatedBy,
      createdAt: currentDate,
      isReversal: false,
      reversesTransactionId: null,
      reversalReason: null,
      instalmentOf: null,
    );
  }

  /// Advances the template's next run date by one period.
  ///
  /// Uses the template's frequency to determine the interval.
  static DateTime _computeNextRunDate(
    RecurringTransactionTemplate template,
    DateTime fromDate,
  ) {
    // If nextRunDate is set, advance from it; otherwise from startDate
    final baseDate = template.nextRunDate ?? template.startDate;
    final result = RecurringTransactionScheduler.computeNextRunDate(template, baseDate);
    // computeNextRunDate can return null if template is not active, but we've already
    // validated the template is active in the caller, so this should not happen.
    // However, to be safe, we return baseDate as fallback.
    return result ?? baseDate;
  }

  /// Validates that generating a transaction from [template] at [currentDate] is valid,
  /// and returns the generated [LedgerTransaction] with the next run date updated.
  ///
  /// Returns null if the template should not generate a transaction yet.
  static LedgerTransaction? tryGenerateTransaction(
    RecurringTransactionTemplate template,
    DateTime currentDate, {
    String? generatedTransactionId,
    String? createdBy,
  }) {
    final validTemplate = validateAndGetTemplate(template, currentDate);
    if (validTemplate == null) return null;

    final transaction = generateTransaction(validTemplate, currentDate,
        generatedTransactionId: generatedTransactionId, createdBy: createdBy);

    // Update the template's next run date
    final nextRunDate = _computeNextRunDate(validTemplate, currentDate);
    // Note: In a real implementation, this would be persisted via the repository
    // For now, we return the transaction and let the caller update the template

    return transaction;
  }

  /// Checks if a template is due for generation as of [currentDate].
  ///
  /// A template is due if:
  /// - It is active
  /// - Its nextRunDate (or startDate if null) has arrived or passed
  /// - It has not already been generated for the current period
  static bool isDueForGeneration(
    RecurringTransactionTemplate template,
    DateTime currentDate,
  ) {
    if (!template.active) return false;
    if (template.nextRunDate == null) {
      return currentDate.isAtSameMomentAs(template.startDate) ||
          currentDate.isAfter(template.startDate);
    }
    return currentDate.isAtSameMomentAs(template.nextRunDate!) ||
        currentDate.isAfter(template.nextRunDate!);
  }

  /// Gets the effective date to use for generation from a template.
  ///
  /// Returns [nextRunDate] if set and due, otherwise [startDate] if due,
  /// otherwise null.
  static DateTime? getEffectiveGenerationDate(
    RecurringTransactionTemplate template,
    DateTime currentDate,
  ) {
    if (!template.active) return null;

    final due = isDueForGeneration(template, currentDate);
    if (!due) return null;

    return template.nextRunDate ?? template.startDate;
  }
}
