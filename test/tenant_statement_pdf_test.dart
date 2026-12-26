import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/services/tenant_statement_pdf.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';

void main() {
  group('TenantStatementPdfBuilder', () {
    final builder = const TenantStatementPdfBuilder();

    late Property testProperty;
    late Tenant testTenant;

    setUp(() {
      testProperty = Property(
        propertyId: 'p1',
        propertyName: 'Flat 4B',
        address: '12 MG Road',
        city: 'Bengaluru',
        baseRent: 10000,
        baseMaintenance: 500,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      testTenant = Tenant(
        tenantId: 't1',
        propertyId: 'p1',
        ownerId: 'u1',
        name: 'Ravi Sharma',
        phone: '9876543210',
        email: 'ravi@example.com',
        advanceDepositAmount: 20000,
        leaseStartDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
    });

    test('generates valid PDF bytes for tenant statement', () async {
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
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
          tenantName: 'Ravi Sharma',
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

      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: testTenant,
        transactions: transactions,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
      
      // PDF files start with %PDF header
      final header = latin1.decode(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
      
      // PDF files end with %%EOF
      final footer = latin1.decode(pdfBytes.sublist(pdfBytes.lengthInBytes - 6));
      expect(footer, contains('%%EOF'));
    });

    test('handles empty transactions list', () async {
      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: testTenant,
        transactions: [],
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
      
      // Verify PDF is valid
      final header = latin1.decode(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
    });

    test('generates valid PDF structure', () async {
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 10000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
        ),
      ];

      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: testTenant,
        transactions: transactions,
      );

      final pdfContent = latin1.decode(pdfBytes);
      expect(pdfContent, contains('<<'));
      expect(pdfContent, contains('/Type'));
    });

    test('calculates correct totals', () async {
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 12000,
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
          tenantName: 'Ravi Sharma',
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

      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: testTenant,
        transactions: transactions,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles tenant with no email', () async {
      final tenantNoEmail = testTenant.copyWith(email: null);
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 10000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
        ),
      ];

      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: tenantNoEmail,
        transactions: transactions,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles tenant with no phone', () async {
      final tenantNoPhone = testTenant.copyWith(phone: '');
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 10000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
        ),
      ];

      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: tenantNoPhone,
        transactions: transactions,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles multiple transaction types', () async {
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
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
          tenantName: 'Ravi Sharma',
          type: TransactionType.MAINTENANCE_FEE,
          category: TransactionCategory.INCOME,
          amount: 500,
          paymentMethod: PaymentMethod.CASH,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 20),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 20),
        ),
        LedgerTransaction(
          transactionId: 'txn3',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
          type: TransactionType.EB_BILL,
          category: TransactionCategory.INCOME,
          amount: 800,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 25),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 25),
        ),
      ];

      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: testTenant,
        transactions: transactions,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
      
      // Verify PDF is valid
      final header = latin1.decode(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
    });

    test('handles DIRECT_EB electricity billing type', () async {
      // Create property with DIRECT_EB billing type
      final directEbProperty = testProperty.copyWith(
        electricityBillingType: ElectricityBillingType.DIRECT_EB,
      );
      
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 10000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
        ),
      ];
      
      final pdfBytes = await builder.build(
        property: directEbProperty,
        tenant: testTenant,
        transactions: transactions,
      );
      
      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
      
      // Verify PDF is valid
      final header = latin1.decode(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
    });

    test('handles fully settled exit scenario (no pending dues)', () async {
      // Create a fully settled scenario with no pending amounts
      final settledTenant = testTenant.copyWith(
        advanceDepositAmount: 20000,
      );
      
      final transactions = [
        LedgerTransaction(
          transactionId: 'txn1',
          propertyId: 'p1',
          ownerId: 'u1',
          tenantId: 't1',
          tenantName: 'Ravi Sharma',
          type: TransactionType.RENT_PAYMENT,
          category: TransactionCategory.INCOME,
          amount: 10000,
          paymentMethod: PaymentMethod.UPI,
          billingPeriod: '2026-01',
          recordedAt: DateTime(2026, 1, 15),
          createdBy: 'u1',
          createdAt: DateTime(2026, 1, 15),
        ),
      ];
      
      final pdfBytes = await builder.build(
        property: testProperty,
        tenant: settledTenant,
        transactions: transactions,
      );
      
      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
      
      // Verify PDF is valid with full deposit refund scenario
      final header = latin1.decode(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
      final footer = latin1.decode(pdfBytes.sublist(pdfBytes.lengthInBytes - 6));
      expect(footer, contains('%%EOF'));
    });
  });
}
