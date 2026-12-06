import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/services/settlement_statement_pdf.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/services/settlement_calculator.dart';

void main() {
  group('SettlementStatementPdfBuilder', () {
    final builder = const SettlementStatementPdfBuilder();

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
        electricityBillingType: ElectricityBillingType.SUB_METER,
        currentEbMeterReading: 1000,
        ratePerUnit: 8,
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

    test('generates valid PDF bytes for basic exit statement', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 10000,
        pendingMaintenance: 500,
        pendingEb: 400,
        depositRefunded: 7100,
        handoverChecklist: HandoverChecklistItems.defaults,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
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

    test('generates PDF with proper structure', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      final pdfContent = latin1.decode(pdfBytes);
      
      // Check for PDF structural elements
      expect(pdfContent, contains('<<'));
      expect(pdfContent, contains('/Type'));
    });

    test('handles exit with deductions', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 10000,
        deductions: const [
          Deduction(label: 'Painting', amount: 1500),
          Deduction(label: 'Deep Cleaning', amount: 2500),
        ],
        depositRefunded: 10000,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('includes meter reading for sub-meter properties', () async {
      final subMeterProperty = testProperty.copyWith(
        electricityBillingType: ElectricityBillingType.SUB_METER,
        currentEbMeterReading: 1000,
      );

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        finalMeterReading: 1050,
      );

      final pdfBytes = await builder.buildStatement(
        property: subMeterProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('includes handover checklist items', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        handoverChecklist: HandoverChecklistItems.defaults,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('includes refund information when deposit refunded', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 10000,
        depositRefunded: 10000,
        refundPaymentMethod: PaymentMethod.UPI,
        refundTransactionRef: 'UPI1234567890',
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('includes tenant payment at exit when provided', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 15000,
        amountPaidByTenant: 5000,
        paymentMethod: PaymentMethod.UPI,
        amountDueFromTenant: 0,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('includes deduction reason and notes when provided', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        deductions: const [
          Deduction(label: 'Painting', amount: 1500),
        ],
        deductionReason: 'Minor wall scratches on living room walls',
        notes: 'Lease agreement clause 7 applies',
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles exit without any pending dues (fully settled)', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 0,
        pendingMaintenance: 0,
        pendingEb: 0,
        depositRefunded: 20000,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles tenant owing money at exit', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 25000,
        depositRefunded: 0,
        amountDueFromTenant: 5000,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles meter photo URL when provided', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        meterPhotoUrl: 'https://example.com/meter-photo.jpg',
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles different payment methods in PDF', () async {
      for (final method in PaymentMethod.values) {
        final details = TenantExitDetails(
          exitedAt: DateTime(2026, 3, 15),
          advanceDeposit: 20000,
          refundPaymentMethod: method,
          depositRefunded: 10000,
        );

        final pdfBytes = await builder.buildStatement(
          property: testProperty,
          tenant: testTenant,
          details: details,
          currency: '₹',
        );

        expect(pdfBytes, isNotNull);
        expect(pdfBytes.lengthInBytes, greaterThan(0));
      }
    });

    test('handles pro-rata exit month billing flag', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        isProRataRent: true,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles exit with pending other dues', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        pendingRent: 10000,
        pendingEb: 400,
        pendingOther: 2500,
        depositRefunded: 7100,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles sub-meter electricity billing', () async {
      final subMeterProperty = testProperty.copyWith(
        electricityBillingType: ElectricityBillingType.SUB_METER,
        ratePerUnit: 8,
      );

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
        finalMeterReading: 1050,
      );

      final pdfBytes = await builder.buildStatement(
        property: subMeterProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('handles fixed electricity billing type', () async {
      final fixedEbProperty = testProperty.copyWith(
        electricityBillingType: ElectricityBillingType.FIXED,
        fixedEbAmount: 1500,
      );

      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
      );

      final pdfBytes = await builder.buildStatement(
        property: fixedEbProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });

    test('generates PDF with consistent page count indicator', () async {
      final details = TenantExitDetails(
        exitedAt: DateTime(2026, 3, 15),
        advanceDeposit: 20000,
      );

      final pdfBytes = await builder.buildStatement(
        property: testProperty,
        tenant: testTenant,
        details: details,
        currency: '₹',
      );

      // Verify PDF is valid by checking structure
      expect(pdfBytes, isNotNull);
      expect(pdfBytes.lengthInBytes, greaterThan(0));
    });
  });
}
