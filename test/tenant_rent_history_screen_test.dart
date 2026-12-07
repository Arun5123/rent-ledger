import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/presentation/screens/tenants/tenant_rent_history_screen.dart';
import 'package:rentledger/providers/app_providers.dart';
import 'package:rentledger/providers/auth_providers.dart';
import 'package:rentledger/providers/tenant_providers.dart';
import 'package:rentledger/providers/transaction_providers.dart';

void main() {
  group('TenantRentHistoryScreen', () {
    testWidgets('shows transaction history list', (tester) async {
      final now = DateTime.now();
      final tenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'John Doe',
        phone: '9876543210',
        leaseStartDate: DateTime(now.year, now.month, 1),
        status: TenantStatus.ACTIVE,
        createdAt: now,
        updatedAt: now,
      );

      final rentPayment = LedgerTransaction(
        transactionId: 'txn1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        tenantName: 'John Doe',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000,
        paymentMethod: PaymentMethod.UPI,
        billingPeriod: '2024-01',
        recordedAt: now,
        createdBy: 'u1',
        createdAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUidProvider.overrideWithValue('u1'),
            allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
            tenantTransactionsProvider('t1').overrideWith((ref) => [rentPayment]),
          ],
          child: const MaterialApp(
            home: TenantRentHistoryScreen(tenantId: 't1'),
          ),
        ),
      );

      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('John Doe · History'), findsOneWidget);
      expect(find.textContaining('Rent'), findsOneWidget);
      // Check for the amount in some form
      expect(find.byType(ListTile), findsOneWidget);
    });

    testWidgets('shows empty state when no transactions', (tester) async {
      final tenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Jane Doe',
        phone: '9876543211',
        leaseStartDate: DateTime.now(),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUidProvider.overrideWithValue('u1'),
            allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
            tenantTransactionsProvider('t1').overrideWith((ref) => []),
          ],
          child: const MaterialApp(
            home: TenantRentHistoryScreen(tenantId: 't1'),
          ),
        ),
      );

      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('No transactions yet'), findsOneWidget);
      expect(find.text('No payments or adjustments recorded for this tenant.'), findsOneWidget);
    });

    testWidgets('shows summary with totals', (tester) async {
      final tenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Bob Smith',
        phone: '9876543212',
        leaseStartDate: DateTime.now(),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final rentPayment = LedgerTransaction(
        transactionId: 'txn1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        tenantName: 'Bob Smith',
        type: TransactionType.RENT_PAYMENT,
        category: TransactionCategory.INCOME,
        amount: 15000,
        paymentMethod: PaymentMethod.UPI,
        billingPeriod: '2024-01',
        recordedAt: DateTime.now(),
        createdBy: 'u1',
        createdAt: DateTime.now(),
      );

      final maintenance = LedgerTransaction(
        transactionId: 'txn2',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        tenantName: 'Bob Smith',
        type: TransactionType.MAINTENANCE_FEE,
        category: TransactionCategory.INCOME,
        amount: 500,
        paymentMethod: PaymentMethod.CASH,
        billingPeriod: '2024-01',
        recordedAt: DateTime.now(),
        createdBy: 'u1',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUidProvider.overrideWithValue('u1'),
            allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
            tenantTransactionsProvider('t1').overrideWith((ref) => [rentPayment, maintenance]),
          ],
          child: const MaterialApp(
            home: TenantRentHistoryScreen(tenantId: 't1'),
          ),
        ),
      );

      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('Total Income'), findsOneWidget);
      expect(find.text('Transactions'), findsOneWidget);
      expect(find.text('Net'), findsOneWidget);
    });
  });
}
