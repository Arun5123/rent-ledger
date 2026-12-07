import 'dart:math' as math;

import '../../core/errors/app_exception.dart';
import '../models/enums.dart';
import '../models/tenant.dart';

abstract final class ExitSettlementValidator {
  static void validateExit(TenantExitDetails details) {
    if (!details.depositRefunded.isFinite ||
        !details.netSettlement.isFinite ||
        details.depositRefunded < 0 ||
        details.depositRefunded > math.max(0.0, details.netSettlement)) {
      throw const AppException(
        'The refund cannot exceed the refundable settlement amount.',
      );
    }
    if (!details.amountDueFromTenant.isFinite ||
        !details.amountPaidByTenant.isFinite ||
        details.amountDueFromTenant < 0 ||
        details.amountPaidByTenant < 0 ||
        details.amountPaidByTenant > details.amountDueFromTenant) {
      throw const AppException(
        'The payment cannot exceed the outstanding settlement amount.',
      );
    }
  }

  static void validateNotExited({
    required TenantStatus status,
    required bool hasExitDetails,
  }) {
    if (status == TenantStatus.EXITED || hasExitDetails) {
      throw const AppException('This tenant already has an exit settlement.');
    }
  }

  static void validatePostExitPayment({
    required TenantExitDetails? details,
    required TenantStatus status,
    required double amountPaid,
  }) {
    if (details == null || status != TenantStatus.EXITED) {
      throw const AppException('Tenant has no exit settlement records.');
    }
    if (amountPaid <= 0) {
      throw const AppException('Settlement payment must be greater than zero.');
    }
    if (!amountPaid.isFinite ||
        !details.amountDueFromTenant.isFinite ||
        amountPaid > details.amountDueFromTenant) {
      throw const AppException(
        'The payment cannot exceed the outstanding settlement amount.',
      );
    }
  }
}
