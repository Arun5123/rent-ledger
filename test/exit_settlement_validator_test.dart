import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/core/errors/app_exception.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/services/exit_settlement_validator.dart';

void main() {
  final exit = TenantExitDetails(
    exitedAt: DateTime(2026, 12, 1),
    advanceDeposit: 20000,
    pendingRent: 12000,
    amountDueFromTenant: 8000,
  );

  group('ExitSettlementValidator.validateExit', () {
    test('accepts a refund up to the refundable settlement amount', () {
      final details = TenantExitDetails(
        exitedAt: exit.exitedAt,
        advanceDeposit: 20000,
        pendingRent: 12000,
        depositRefunded: 8000,
      );

      expect(
          () => ExitSettlementValidator.validateExit(details), returnsNormally);
    });

    test('rejects an excess refund', () {
      final details = TenantExitDetails(
        exitedAt: exit.exitedAt,
        advanceDeposit: 20000,
        pendingRent: 12000,
        depositRefunded: 8001,
      );

      expect(
        () => ExitSettlementValidator.validateExit(details),
        throwsA(isA<AppException>()),
      );
    });

    test('rejects a non-finite refund that could bypass the excess check', () {
      final details = exit.copyWith(depositRefunded: double.nan);

      expect(
        () => ExitSettlementValidator.validateExit(details),
        throwsA(isA<AppException>()),
      );
    });

    test('rejects an exit that pays more than its outstanding dues', () {
      final details = exit.copyWith(amountPaidByTenant: 8001);

      expect(
        () => ExitSettlementValidator.validateExit(details),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('ExitSettlementValidator.validateNotExited', () {
    test('rejects a second exit settlement', () {
      expect(
        () => ExitSettlementValidator.validateNotExited(
          status: TenantStatus.EXITED,
          hasExitDetails: true,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('rejects records with exit details even if status is stale', () {
      expect(
        () => ExitSettlementValidator.validateNotExited(
          status: TenantStatus.ACTIVE,
          hasExitDetails: true,
        ),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('ExitSettlementValidator.validatePostExitPayment', () {
    test('accepts a payment within the remaining balance', () {
      expect(
        () => ExitSettlementValidator.validatePostExitPayment(
          details: exit,
          status: TenantStatus.EXITED,
          amountPaid: 8000,
        ),
        returnsNormally,
      );
    });

    test('rejects an overpayment', () {
      expect(
        () => ExitSettlementValidator.validatePostExitPayment(
          details: exit,
          status: TenantStatus.EXITED,
          amountPaid: 8001,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('rejects a non-finite post-exit payment', () {
      expect(
        () => ExitSettlementValidator.validatePostExitPayment(
          details: exit,
          status: TenantStatus.EXITED,
          amountPaid: double.nan,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('rejects a duplicate payment after the balance is settled', () {
      expect(
        () => ExitSettlementValidator.validatePostExitPayment(
          details: exit.copyWith(amountDueFromTenant: 0),
          status: TenantStatus.EXITED,
          amountPaid: 1,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('rejects a payment for an active tenant', () {
      expect(
        () => ExitSettlementValidator.validatePostExitPayment(
          details: exit,
          status: TenantStatus.ACTIVE,
          amountPaid: 1,
        ),
        throwsA(isA<AppException>()),
      );
    });
  });
}
