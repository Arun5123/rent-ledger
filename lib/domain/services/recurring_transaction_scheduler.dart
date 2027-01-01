import 'dart:math' as math;

import '../../core/utils/json_utils.dart';
import '../models/enums.dart';
import '../models/recurring_transaction_template.dart';

/// Service for computing next occurrence dates for recurring transaction templates.
///
/// Handles month-end clamping for monthly, quarterly, and yearly frequencies.
/// Pure Dart — no Flutter dependencies.
abstract final class RecurringTransactionScheduler {
  /// Computes the next run date after [fromDate] for the given template.
  ///
  /// Uses the template's frequency to advance by 1, 3, or 12 months.
  /// Applies month-end clamping so Jan 31 → Feb 28/29 (not Mar 3).
  ///
  /// Returns null if the template is not active or [fromDate] is before
  /// the template's [startDate].
  static DateTime? computeNextRunDate(
    RecurringTransactionTemplate template,
    DateTime fromDate,
  ) {
    if (!template.active) return null;
    if (fromDate.isBefore(template.startDate)) return null;

    int monthsToAdd;
    switch (template.frequency) {
      case TransactionFrequency.MONTHLY:
        monthsToAdd = 1;
      case TransactionFrequency.QUARTERLY:
        monthsToAdd = 3;
      case TransactionFrequency.YEARLY:
        monthsToAdd = 12;
    }

    return _addMonthsClamped(template.startDate, monthsToAdd, fromDate);
  }

  /// Computes the next run date after the template's current [nextRunDate].
  ///
  /// If [nextRunDate] is null, computes from [startDate].
  /// Returns null if the template is not active.
  static DateTime? advanceNextRunDate(RecurringTransactionTemplate template) {
    if (!template.active) return null;

    final fromDate = template.nextRunDate ?? template.startDate;
    return computeNextRunDate(template, fromDate);
  }

  /// Adds [monthsToAdd] months to [baseDate], clamping to month-end.
  ///
  /// Example: Jan 31 + 1 month = Feb 28 (or 29 in leap year), not Mar 3.
  /// Uses the day from [baseDate] but clamps to the last day of the target month.
  static DateTime _addMonthsClamped(
    DateTime baseDate,
    int monthsToAdd,
    DateTime fromDate,
  ) {
    // Calculate target year/month from baseDate
    var targetYear = baseDate.year;
    var targetMonth = baseDate.month + monthsToAdd;

    // Normalize month overflow
    while (targetMonth > 12) {
      targetMonth -= 12;
      targetYear += 1;
    }
    while (targetMonth < 1) {
      targetMonth += 12;
      targetYear -= 1;
    }

    // Start with the same day as baseDate
    final baseDay = baseDate.day;

    // Find last day of target month
    final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = math.min(baseDay, lastDayOfTargetMonth);

    // Build candidate date at the clamped day
    var candidate = DateTime(
      targetYear,
      targetMonth,
      clampedDay,
      baseDate.hour,
      baseDate.minute,
      baseDate.second,
      baseDate.millisecond,
      baseDate.microsecond,
    );

    // If candidate is before or equal to fromDate, keep adding periods
    while (!candidate.isAfter(fromDate)) {
      targetMonth += monthsToAdd;
      while (targetMonth > 12) {
        targetMonth -= 12;
        targetYear += 1;
      }
      while (targetMonth < 1) {
        targetMonth += 12;
        targetYear -= 1;
      }
      final lastDay = DateTime(targetYear, targetMonth + 1, 0).day;
      final newClampedDay = math.min(baseDay, lastDay);
      candidate = DateTime(
        targetYear,
        targetMonth,
        newClampedDay,
        baseDate.hour,
        baseDate.minute,
        baseDate.second,
        baseDate.millisecond,
        baseDate.microsecond,
      );
    }

    return JsonUtils.money(candidate.millisecondsSinceEpoch.toDouble()) ==
            candidate.millisecondsSinceEpoch.toDouble()
        ? candidate
        : candidate;
  }
}
