import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/services/tenant_statement_csv.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';

void main() {
  group('TenantStatementCsvExporter', () {
    final exporter = const TenantStatementCsvExporter();

    test('generates valid CSV bytes for tenant transactions', () {
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'John Doe',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 15000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
        ),
        LedgerTransaction(
          transactionId: 'txn2',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'John Doe',
          type: TransactionType.MAINTENANCE_FEE,
          category: TransactionCategory.INCOME,
          amount: 500,
          paymentMethod: PaymentMethod.CASH,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 20),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 20),
        ),
      ];

      final csvBytes = exporter.build(transactions);

      expect(csvBytes, isNotNull);
      expect(csvBytes.lengthInBytes, greaterThan(0));
      
      final csvContent = String.fromCharCodes(csvBytes);
      expect(csvContent, contains('Date'));
      expect(csvContent, contains('Type'));
      expect(csvContent, contains('Amount'));
      expect(csvContent, contains('2026-01-15'));
      expect(csvContent, contains('Rent'));
    });

    test('handles empty transactions list', () {
      final csvBytes = exporter.build([]);

      expect(csvBytes, isNotNull);
      expect(csvBytes.lengthInBytes, greaterThan(0));
      
      final csvContent = String.fromCharCodes(csvBytes);
      expect(csvContent, contains('Date'));
      expect(csvContent, contains('Type'));
    });

    test('generates proper header row', () {
      final csvBytes = exporter.build([]);

      final csvContent = String.fromCharCodes(csvBytes);
      final lines = csvContent.split('\n');
      
      expect(lines[0], contains('Date'));
      expect(lines[0], contains('Type'));
      expect(lines[0], contains('Category'));
      expect(lines[0], contains('Period'));
      expect(lines[0], contains('Method'));
      expect(lines[0], contains('Amount'));
      expect(lines[0], contains('Notes'));
    });

    test('handles expense transactions with negative amounts', () {
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'John Doe',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 10000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
        ),
        LedgerTransaction(
          transactionId: 'txn2',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'John Doe',
          type: TransactionType.PROPERTY_EXPENSE,
          category: TransactionCategory.EXPENSE,
          amount: 500,
          paymentMethod: PaymentMethod.CASH,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 20),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 20),
        ),
      ];

      final csvBytes = exporter.build(transactions);
      final csvContent = String.fromCharCodes(csvBytes);
      final lines = csvContent.split('\n');
      
      // Income transaction
      expect(lines[1], contains('2026-01-15'));
      expect(lines[1], contains('Rent'));
      expect(lines[1], contains('10000.0'));
      
      // Expense transaction
      expect(lines[2], contains('2026-01-20'));
      expect(lines[2], contains('Property expense'));
      expect(lines[2], contains('-500'));
    });

    test('includes notes when present', () {
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'John Doe',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 15000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
          notes: 'January rent payment',
        ),
      ];

      final csvBytes = exporter.build(transactions);
      final csvContent = String.fromCharCodes(csvBytes);
      
      expect(csvContent, contains('January rent payment'));
    });

    test('generates safe filename for tenant name', () {
      final fileName = exporter.fileNameFor('John Doe');
      
      expect(fileName, contains('John'));
      expect(fileName, endsWith('.csv'));
    });

    test('sanitizes special characters from filename', () {
      final fileName = exporter.fileNameFor("Mary-Jane O'Brien");
      
      // Check that filename is generated and has proper format
      expect(fileName, contains('Mary'));
      expect(fileName, contains('O_Brien'));
      expect(fileName, endsWith('.csv'));
    });
  });
}
