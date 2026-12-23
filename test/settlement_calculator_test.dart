import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/ledger_transaction.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/domain/services/settlement_calculator.dart';

/// The two India-specific calculations the product is built on:
/// sub-meter electricity billing and the tenant exit settlement.
void main() {
  group('EbDetails.calculate', () {
    test('multiplies consumed units by the rate', () {
      final details = EbDetails.calculate(
        previousReading: 1000,
        currentReading: 1050,
        unitRate: 8,
      );

      expect(details.unitsConsumed, 50);
      expect(details.amount, 400);
      expect(details.isValid, isTrue);
    });

    test('never bills negative consumption when the meter is replaced', () {
      final details = EbDetails.calculate(
        previousReading: 1000,
        currentReading: 900,
        unitRate: 8,
      );

      expect(details.unitsConsumed, 0);
      expect(details.amount, 0);
      expect(details.isValid, isFalse);
    });
  });


  group('EbDetails.meterPhotoUrl persistence', () {
    test('toJson includes meterPhotoUrl when set', () {
      final details = EbDetails.calculate(
        previousReading: 1000,
        currentReading: 1050,
        unitRate: 8,
        meterPhotoUrl: 'https://example.com/photo.jpg',
      );

      expect(details.meterPhotoUrl, 'https://example.com/photo.jpg');

      final json = details.toJson();
      expect(json['meterPhotoUrl'], 'https://example.com/photo.jpg');
    });

    test('fromJson recovers meterPhotoUrl from JSON', () {
      final details = EbDetails.fromJson({
        'previousReading': 1000,
        'currentReading': 1050,
        'unitsConsumed': 50,
        'unitRate': 8,
        'amount': 400,
        'meterPhotoUrl': 'https://example.com/photo.jpg',
      });

      expect(details.meterPhotoUrl, 'https://example.com/photo.jpg');
    });

    test('LedgerTransaction persists meterPhotoUrl from EbDetails', () {
      final eb = EbDetails.calculate(
        previousReading: 1000,
        currentReading: 1050,
        unitRate: 8,
        meterPhotoUrl: 'https://example.com/electric-meter.jpg',
      );

      final txn = LedgerTransaction(
        transactionId: 'tx-1',
        propertyId: 'p1',
        ownerId: 'u1',
        tenantId: 't1',
        tenantName: 'John Doe',
        type: TransactionType.EB_BILL,
        category: TransactionCategory.INCOME,
        amount: 400,
        meterPhotoUrl: 'https://example.com/electric-meter.jpg',
        billingPeriod: '2026-01',
        ebDetails: eb,
        recordedAt: DateTime(2026, 1, 15),
        createdBy: 'u1',
        createdAt: DateTime(2026, 1, 15),
      );

      expect(txn.meterPhotoUrl, 'https://example.com/electric-meter.jpg');

      final json = txn.toJson();
      expect(json['ebDetails']['meterPhotoUrl'], 'https://example.com/electric-meter.jpg');
      expect(json['meterPhotoUrl'], 'https://example.com/electric-meter.jpg');
    });

    test('LedgerTransaction fromJson recovers meterPhotoUrl from EbDetails', () {
      final jsonData = {
        'transactionId': 'tx-1',
        'propertyId': 'p1',
        'ownerId': 'u1',
        'type': 'EB_BILL',
        'category': 'INCOME',
        'amount': 400,
        'billingPeriod': '2026-01',
        'ebDetails': {
          'previousReading': 1000,
          'currentReading': 1050,
          'unitsConsumed': 50,
          'unitRate': 8,
          'amount': 400,
          'meterPhotoUrl': 'https://example.com/electric-meter.jpg',
        },
        'recordedAt': DateTime(2026, 1, 15).toUtc(),
        'createdBy': 'u1',
        'createdAt': DateTime(2026, 1, 15).toUtc(),
      };

      final txn = LedgerTransaction.fromJson('tx-1', jsonData);

      expect(txn.meterPhotoUrl, 'https://example.com/electric-meter.jpg');
      expect(txn.ebDetails?.meterPhotoUrl, 'https://example.com/electric-meter.jpg');
    });
  });
  group('SettlementCalculator.calculate', () {
    final property = Property(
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

    final tenant = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: 'u1',
      name: 'Ravi',
      phone: '9876543210',
      advanceDepositAmount: 20000,
      leaseStartDate: DateTime(2026, 1, 1),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

    final transactions = <LedgerTransaction>[
      _txn(TransactionType.RENT_PAYMENT, 10000, DateTime(2026, 1, 5)),
      _txn(TransactionType.RENT_PAYMENT, 10000, DateTime(2026, 2, 5)),
      _txn(TransactionType.MAINTENANCE_FEE, 500, DateTime(2026, 1, 5)),
      _txn(TransactionType.MAINTENANCE_FEE, 500, DateTime(2026, 2, 5)),
      _txn(TransactionType.EB_BILL, 800, DateTime(2026, 2, 5)),
    ];

    test('nets the advance against pending dues and the exit meter reading', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      // Jan, Feb and the exit month March are all billed.
      expect(breakdown.monthsBilled, 3);
      expect(breakdown.expectedRent, 30000);
      expect(breakdown.expectedMaintenance, 1500);

      expect(breakdown.pendingRent, 10000);
      expect(breakdown.pendingMaintenance, 500);

      // 50 units at ₹8 plus the ₹800 already billed, minus the ₹800 collected.
      expect(breakdown.unitsConsumedAtExit, 50);
      expect(breakdown.exitMeterCharge, 400);
      expect(breakdown.expectedEb, 1200);
      expect(breakdown.pendingEb, 400);

      expect(breakdown.totalPending, 10900);
      expect(breakdown.netSettlement, 9100);
      expect(breakdown.refundDue, 9100);
      expect(breakdown.dueFromTenant, 0);
    });

    test('reports money owed by the tenant when dues exceed the advance', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant.copyWith(advanceDepositAmount: 2000),
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2026, 3, 15),
          deductions: const <Deduction>[
            Deduction(label: 'Painting', amount: 1500),
          ],
        ),
      );

      expect(breakdown.totalDeductions, 1500);
      expect(breakdown.netSettlement, lessThan(0));
      expect(breakdown.refundDue, 0);
      expect(breakdown.dueFromTenant, breakdown.netSettlement.abs());

      // Test toExitDetails with tenant payment
      final totalDue = breakdown.dueFromTenant;
      final fullPaymentDetails = breakdown.toExitDetails(
        amountPaidByTenant: totalDue,
        paymentMethod: PaymentMethod.UPI,
      );
      expect(fullPaymentDetails.amountPaidByTenant, totalDue);
      expect(fullPaymentDetails.amountDueFromTenant, 0);
      expect(fullPaymentDetails.paymentMethod, PaymentMethod.UPI);
      expect(fullPaymentDetails.depositRefunded, 0);

      // JSON roundtrip
      final json = fullPaymentDetails.toJson();
      final fromJson = TenantExitDetails.fromJson(json);
      expect(fromJson.amountPaidByTenant, totalDue);
      expect(fromJson.amountDueFromTenant, 0);
      expect(fromJson.paymentMethod, PaymentMethod.UPI);

      // Partial payment
      final partialPaymentDetails = breakdown.toExitDetails(
        amountPaidByTenant: totalDue / 2,
        paymentMethod: PaymentMethod.CASH,
      );
      expect(partialPaymentDetails.amountPaidByTenant, totalDue / 2);
      expect(partialPaymentDetails.amountDueFromTenant, totalDue / 2);
      expect(partialPaymentDetails.paymentMethod, PaymentMethod.CASH);
    });

    test('computes pro-rata rent when isProRataExitMonth is true', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          isProRataExitMonth: true,
          finalMeterReading: 1050,
        ),
      );

      // March has 31 days. 15 days pro-rata = ~4839 rent, ~242 maintenance
      expect(breakdown.isProRata, isTrue);
      expect(breakdown.exitMonthDays, 15); // Day of month (15th)
      expect(breakdown.daysInExitMonth, 31);
      expect(breakdown.exitMonthRent, closeTo(4838.71, 0.1));
      expect(breakdown.exitMonthMaintenance, closeTo(241.94, 0.1));
    });

    test('computes pro-rata rent when tenancy is entirely within the same month', () {
      final sameMonthTenant = tenant.copyWith(leaseStartDate: DateTime(2026, 3, 10));
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: sameMonthTenant,
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2026, 3, 20),
          isProRataExitMonth: true,
          finalMeterReading: 1050,
        ),
      );

      // 11 days occupied (10th to 20th inclusive), March has 31 days
      expect(breakdown.monthsBilled, 1);
      expect(breakdown.isProRata, isTrue);
      expect(breakdown.exitMonthDays, 20); // Day of month (20th)
      expect(breakdown.daysInExitMonth, 31);
      // Actual calculation: (10000 / 31) * 11 = 3548.39
      expect(breakdown.exitMonthRent, closeTo(3548.39, 0.1));
    });

    test('calculateNoticeShortfall computes shortfall rent when notice is unserved', () {
      final result = SettlementCalculator.calculateNoticeShortfall(
        noticeDate: DateTime(2026, 3, 1),
        exitDate: DateTime(2026, 3, 15),
        requiredNoticeDays: 30,
        rentPerMonth: 10000,
      );

      // 14 days served, 16 days shortfall, daily rate = 10000/30 = 333.33
      expect(result.shortfallDays, 16);
      expect(result.shortfallRent, closeTo(5333.33, 0.05));
    });

    test('calculateNoticeShortfall returns zero shortfall when full notice served', () {
      final result = SettlementCalculator.calculateNoticeShortfall(
        noticeDate: DateTime(2026, 2, 1),
        exitDate: DateTime(2026, 3, 15),
        requiredNoticeDays: 30,
        rentPerMonth: 10000,
      );

      expect(result.shortfallDays, 0);
      expect(result.shortfallRent, 0.0);
    });

    test('calculateNoticeShortfall returns zero when requiredNoticeDays is zero or negative', () {
      final result1 = SettlementCalculator.calculateNoticeShortfall(
        noticeDate: DateTime(2026, 3, 1),
        exitDate: DateTime(2026, 3, 15),
        requiredNoticeDays: 0,
        rentPerMonth: 10000,
      );
      expect(result1.shortfallDays, 0);
      expect(result1.shortfallRent, 0.0);

      final result2 = SettlementCalculator.calculateNoticeShortfall(
        noticeDate: DateTime(2026, 3, 1),
        exitDate: DateTime(2026, 3, 15),
        requiredNoticeDays: -5,
        rentPerMonth: 10000,
      );
      expect(result2.shortfallDays, 0);
      expect(result2.shortfallRent, 0.0);
    });

    test('captures refund details, transaction ref, and handover checklist in TenantExitDetails', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      final details = breakdown.toExitDetails(
        amountPaidByTenant: 0,
        paymentMethod: PaymentMethod.BANK_TRANSFER,
        refundTransactionRef: 'TXN-12345',
        handoverChecklist: HandoverChecklistItems.defaults,
        meterPhotoUrl: 'https://example.com/meter.jpg',
        deductionReason: 'Painting and cleaning',
        exitStatementUrl: 'https://example.com/statement.pdf',
        notes: 'Settled amicably',
        depositRefunded: true, // Must pass true to get refund amount
      );

      expect(details.amountPaidByTenant, 0);
      expect(details.paymentMethod, PaymentMethod.BANK_TRANSFER);
      expect(details.refundTransactionRef, 'TXN-12345');
      expect(details.handoverChecklist, HandoverChecklistItems.defaults);
      expect(details.meterPhotoUrl, 'https://example.com/meter.jpg');
      expect(details.deductionReason, 'Painting and cleaning');
      expect(details.exitStatementUrl, 'https://example.com/statement.pdf');
      expect(details.notes, 'Settled amicably');
      expect(details.depositRefunded, 9100);
      expect(details.amountDueFromTenant, 0);
    });

    test('handles DIRECT_EB property (tenant pays electricity directly)', () {
      final directEbProperty = property.copyWith(
        electricityBillingType: ElectricityBillingType.DIRECT_EB,
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: directEbProperty,
          tenant: tenant,
          transactions: transactions, // Has 1 EB bill of 800 and final reading 1050
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      // For DIRECT_EB: expectedEb should be 0 (tenant pays EB directly)
      // paidEb should still count what was collected (800)
      expect(breakdown.expectedEb, 0.0);
      expect(breakdown.paidEb, 800);
      expect(breakdown.pendingEb, 0.0);
      // unitsConsumedAtExit is still computed (for display) but exitMeterCharge is 0
      expect(breakdown.unitsConsumedAtExit, 50);
      expect(breakdown.exitMeterCharge, 0.0);
      expect(breakdown.ratePerUnit, 8.0); // Property rate preserved
    });

    test('handles FIXED electricity billing type', () {
      final fixedEbProperty = property.copyWith(
        electricityBillingType: ElectricityBillingType.FIXED,
        fixedEbAmount: 1500,
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: fixedEbProperty,
          tenant: tenant,
          transactions: transactions, // Has 1 EB bill of 800
          exitDate: DateTime(2026, 3, 15),
        ),
      );

      // 3 months * 1500 = 4500 expected, 800 paid = 3700 pending
      expect(breakdown.expectedEb, 4500);
      expect(breakdown.paidEb, 800);
      expect(breakdown.pendingEb, 3700);
    });

    test('handles FIXED electricity billing type with pro-rata exit month', () {
      final fixedEbProperty = property.copyWith(
        electricityBillingType: ElectricityBillingType.FIXED,
        fixedEbAmount: 1500,
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: fixedEbProperty,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          isProRataExitMonth: true,
        ),
      );

      // Jan, Feb full (2 * 1500 = 3000), March pro-rata 15/31 * 1500 ≈ 725.81
      expect(breakdown.expectedEb, closeTo(3725.81, 0.05));
      expect(breakdown.isProRata, isTrue);
    });

    test('uses ratePerUnitOverride when provided', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
          ratePerUnitOverride: 10.0, // Override from 8 to 10
        ),
      );

      expect(breakdown.ratePerUnit, 10.0);
      // 50 units * 10 = 500 exit charge + 800 billed = 1300 expected, 800 paid = 500 pending
      expect(breakdown.exitMeterCharge, 500);
      expect(breakdown.expectedEb, 1300);
      expect(breakdown.pendingEb, 500);
    });

    test('includes pendingOther in settlement', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
          pendingOther: 2500, // e.g., water charges, parking
        ),
      );

      expect(breakdown.pendingOther, 2500);
      expect(breakdown.totalPending, 10900 + 2500); // previous 10900 + 2500
      expect(breakdown.netSettlement, 9100 - 2500); // 6600
    });

    test('does NOT automatically add notice shortfall - it is a UI-only feature added as deduction in wizard', () {
      // Notice shortfall is calculated by the wizard UI when user enables the checkbox
      // and added as a manual deduction. The calculator itself does not auto-add it.
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
          noticeDate: DateTime(2026, 3, 1),
          requiredNoticeDays: 30,
        ),
      );

      // No automatic deduction for notice shortfall
      expect(breakdown.totalDeductions, 0);
      expect(breakdown.pendingRent, 10000);
      expect(breakdown.netSettlement, 9100);
    });

    test('handles tenant with rentOverride and maintenanceOverride', () {
      final overrideTenant = tenant.copyWith(
        rentOverride: 12000,
        maintenanceOverride: 800,
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: overrideTenant,
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      // 3 months * 12000 = 36000 rent, 3 * 800 = 2400 maintenance
      expect(breakdown.rentPerMonth, 12000);
      expect(breakdown.maintenancePerMonth, 800);
      expect(breakdown.expectedRent, 36000);
      expect(breakdown.expectedMaintenance, 2400);
    });

    // NEW TESTS FOR EDGE CASES AND MISSING COVERAGE

    test('includes WATER_BILL transactions in paidEb calculation', () {
      // WATER_BILL is treated same as EB_BILL for paidEb calculation
      final transactionsWithWater = <LedgerTransaction>[
        ...transactions,
        _txn(TransactionType.WATER_BILL, 300, DateTime(2026, 2, 10)),
      ];
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactionsWithWater,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      // paidEb should include both EB_BILL (800) and WATER_BILL (300)
      expect(breakdown.paidEb, 1100);
      // expectedEb includes exit meter charge (50 * 8 = 400) + 800 billed = 1200
      // pendingEb = 1200 - 1100 = 100
      expect(breakdown.expectedEb, 1200);
      expect(breakdown.pendingEb, 100);
    });

    test('handles multiple deductions correctly', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
          deductions: const <Deduction>[
            Deduction(label: 'Painting', amount: 1500),
            Deduction(label: 'Deep Cleaning', amount: 2000),
            Deduction(label: 'Key Replacement', amount: 500),
          ],
        ),
      );

      expect(breakdown.deductions.length, 3);
      expect(breakdown.totalDeductions, 4000);
      expect(breakdown.netSettlement, 9100 - 4000); // 5100
      expect(breakdown.refundDue, 5100);
    });

    test('handles empty deductions list', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
          deductions: const <Deduction>[],
        ),
      );

      expect(breakdown.deductions, isEmpty);
      expect(breakdown.totalDeductions, 0);
    });

    test('handles negative pendingOther (should not happen but defensive)', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
          pendingOther: -1000,
        ),
      );

      // pendingOther uses JsonUtils.money which may round, but negative is allowed
      expect(breakdown.pendingOther, -1000);
    });

    test('handles exit date on last day of month correctly', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 31), // Last day of March
          finalMeterReading: 1050,
          isProRataExitMonth: true,
        ),
      );

      // 31 days out of 31 = full month rent
      expect(breakdown.exitMonthDays, 31);
      expect(breakdown.daysInExitMonth, 31);
      expect(breakdown.exitMonthRent, 10000);
      expect(breakdown.exitMonthMaintenance, 500);
    });

    test('handles exit date on first day of month correctly', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 1), // First day of March
          finalMeterReading: 1050,
          isProRataExitMonth: true,
        ),
      );

      // 1 day out of 31
      expect(breakdown.exitMonthDays, 1);
      expect(breakdown.daysInExitMonth, 31);
      expect(breakdown.exitMonthRent, closeTo(322.58, 0.1));
      expect(breakdown.exitMonthMaintenance, closeTo(16.13, 0.1));
    });

    test('handles February exit date with leap year', () {
      final febTenant = tenant.copyWith(leaseStartDate: DateTime(2024, 1, 1));
      final febProperty = Property(
        propertyId: 'p1',
        propertyName: 'Flat 4B',
        address: '12 MG Road',
        city: 'Bengaluru',
        baseRent: 10000,
        baseMaintenance: 500,
        electricityBillingType: ElectricityBillingType.SUB_METER,
        currentEbMeterReading: 1000,
        ratePerUnit: 8,
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 1),
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: febProperty,
          tenant: febTenant,
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2024, 2, 29), // Leap year Feb 29
          finalMeterReading: 1050,
          isProRataExitMonth: true,
        ),
      );

      expect(breakdown.daysInExitMonth, 29);
      expect(breakdown.exitMonthDays, 29);
      expect(breakdown.exitMonthRent, 10000);
    });

    test('handles February exit date non-leap year', () {
      final febTenant = tenant.copyWith(leaseStartDate: DateTime(2025, 1, 1));
      final febProperty = Property(
        propertyId: 'p1',
        propertyName: 'Flat 4B',
        address: '12 MG Road',
        city: 'Bengaluru',
        baseRent: 10000,
        baseMaintenance: 500,
        electricityBillingType: ElectricityBillingType.SUB_METER,
        currentEbMeterReading: 1000,
        ratePerUnit: 8,
        createdAt: DateTime(2025, 1, 1),
        updatedAt: DateTime(2025, 1, 1),
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: febProperty,
          tenant: febTenant,
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2025, 2, 28), // Non-leap year Feb 28
          finalMeterReading: 1050,
          isProRataExitMonth: true,
        ),
      );

      expect(breakdown.daysInExitMonth, 28);
      expect(breakdown.exitMonthDays, 28);
      expect(breakdown.exitMonthRent, 10000);
    });

    test('handles zero advance deposit', () {
      final zeroDepositTenant = tenant.copyWith(advanceDepositAmount: 0);
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: zeroDepositTenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      expect(breakdown.advanceDeposit, 0);
      expect(breakdown.netSettlement, -10900);
      expect(breakdown.refundDue, 0);
      expect(breakdown.dueFromTenant, 10900);
    });

    test('handles zero base rent and maintenance (edge case)', () {
      final zeroRentProperty = property.copyWith(baseRent: 0, baseMaintenance: 0);
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: zeroRentProperty,
          tenant: tenant,
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      expect(breakdown.rentPerMonth, 0);
      expect(breakdown.maintenancePerMonth, 0);
      expect(breakdown.expectedRent, 0);
      expect(breakdown.expectedMaintenance, 0);
      expect(breakdown.pendingRent, 0);
      expect(breakdown.pendingMaintenance, 0);
    });

    test('handles only expense transactions (non-income) correctly ignored', () {
      // These should not be counted as paid
      final expenseTransactions = <LedgerTransaction>[
        _txn(TransactionType.RENT_PAYMENT, 10000, DateTime(2026, 1, 5)),
        _txn(TransactionType.MAINTENANCE_FEE, 500, DateTime(2026, 1, 5)),
        _txn(TransactionType.EB_BILL, 800, DateTime(2026, 2, 5)),
        // These are expenses (category = EXPENSE), should not count towards paid
        _txnExpense(TransactionType.RENT_PAYMENT, 5000, DateTime(2026, 2, 5)),
        _txnExpense(TransactionType.EB_BILL, 400, DateTime(2026, 2, 10)),
      ];
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: expenseTransactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      // Only income transactions counted: rent=10000, maintenance=500, eb=800
      expect(breakdown.paidRent, 10000);
      expect(breakdown.paidMaintenance, 500);
      expect(breakdown.paidEb, 800);
    });

    test('handles ADVANCE_RECEIVED and ADVANCE_REFUND as non-recurring', () {
      final transactionsWithAdvance = <LedgerTransaction>[
        ...transactions,
        _txn(TransactionType.ADVANCE_RECEIVED, 5000, DateTime(2026, 2, 1)),
        _txn(TransactionType.ADVANCE_REFUND, 3000, DateTime(2026, 3, 1)),
      ];
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactionsWithAdvance,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      // ADVANCE_RECEIVED and ADVANCE_REFUND are not recurring income, should not affect paidRent/paidMaintenance/paidEb
      expect(breakdown.paidRent, 20000);
      expect(breakdown.paidMaintenance, 1000);
      expect(breakdown.paidEb, 800);
    });

    test('handles negative meter reading difference gracefully', () {
      // If final reading is less than previous (meter replaced), units consumed should be 0
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 900, // Less than previous reading of 1000
        ),
      );

      expect(breakdown.unitsConsumedAtExit, 0);
      expect(breakdown.exitMeterCharge, 0);
      // expectedEb = 800 (billed) + 0 (exit charge) = 800
      // paidEb = 800
      // pendingEb = 0
      expect(breakdown.expectedEb, 800);
      expect(breakdown.pendingEb, 0);
    });

    test('handles toExitDetails with all optional parameters', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant,
          transactions: transactions,
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      final details = breakdown.toExitDetails(
        amountPaidByTenant: 0,
        paymentMethod: PaymentMethod.CASH,
        refundPaymentMethod: PaymentMethod.BANK_TRANSFER,
        refundTransactionRef: 'REF-001',
        isProRataRent: true,
        handoverChecklist: ['Custom item 1', 'Custom item 2'],
        meterPhotoUrl: 'https://example.com/meter2.jpg',
        deductionReason: 'Damage to walls',
        exitStatementUrl: 'https://example.com/statement2.pdf',
        notes: 'Custom notes here',
        depositRefunded: true, // Must pass true to get refund amount
      );

      expect(details.amountPaidByTenant, 0);
      expect(details.paymentMethod, PaymentMethod.CASH);
      expect(details.refundPaymentMethod, PaymentMethod.BANK_TRANSFER);
      expect(details.refundTransactionRef, 'REF-001');
      expect(details.isProRataRent, true);
      expect(details.handoverChecklist, ['Custom item 1', 'Custom item 2']);
      expect(details.meterPhotoUrl, 'https://example.com/meter2.jpg');
      expect(details.deductionReason, 'Damage to walls');
      expect(details.exitStatementUrl, 'https://example.com/statement2.pdf');
      expect(details.notes, 'Custom notes here');
      expect(details.depositRefunded, 9100);
    });

    test('handles toExitDetails with partial tenant payment', () {
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: property,
          tenant: tenant.copyWith(advanceDepositAmount: 5000),
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2026, 3, 15),
          deductions: const <Deduction>[Deduction(label: 'Damage', amount: 2000)],
        ),
      );

      // Total pending = 3*10000 + 3*500 + 3*800 (eb) + 2000 = 30000+1500+2400+2000 = 35900
      // Advance = 5000
      // Net = 5000 - 35900 = -30900
      // Due from tenant = 30900
      final dueFromTenant = breakdown.dueFromTenant;
      
      // Tenant pays half
      final details = breakdown.toExitDetails(
        amountPaidByTenant: dueFromTenant / 2,
        paymentMethod: PaymentMethod.UPI,
      );

      expect(details.amountPaidByTenant, dueFromTenant / 2);
      expect(details.amountDueFromTenant, dueFromTenant / 2);
      expect(details.depositRefunded, 0);
    });

    test('handles tenant exit on same day as lease start (1 day occupancy)', () {
      final sameDayTenant = tenant.copyWith(leaseStartDate: DateTime(2026, 3, 15));
      final sameDayProperty = Property(
        propertyId: 'p1',
        propertyName: 'Flat 4B',
        address: '12 MG Road',
        city: 'Bengaluru',
        baseRent: 10000,
        baseMaintenance: 500,
        electricityBillingType: ElectricityBillingType.SUB_METER,
        currentEbMeterReading: 1000,
        ratePerUnit: 8,
        createdAt: DateTime(2026, 3, 15),
        updatedAt: DateTime(2026, 3, 15),
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: sameDayProperty,
          tenant: sameDayTenant,
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
        ),
      );

      expect(breakdown.monthsBilled, 1);
      expect(breakdown.expectedRent, 10000);
      expect(breakdown.expectedMaintenance, 500);
    });

    test('handles tenant exit on same day as lease start with pro-rata', () {
      final sameDayTenant = tenant.copyWith(leaseStartDate: DateTime(2026, 3, 15));
      final sameDayProperty = Property(
        propertyId: 'p1',
        propertyName: 'Flat 4B',
        address: '12 MG Road',
        city: 'Bengaluru',
        baseRent: 10000,
        baseMaintenance: 500,
        electricityBillingType: ElectricityBillingType.SUB_METER,
        currentEbMeterReading: 1000,
        ratePerUnit: 8,
        createdAt: DateTime(2026, 3, 15),
        updatedAt: DateTime(2026, 3, 15),
      );
      
      final breakdown = SettlementCalculator.calculate(
        SettlementInput(
          property: sameDayProperty,
          tenant: sameDayTenant,
          transactions: const <LedgerTransaction>[],
          exitDate: DateTime(2026, 3, 15),
          finalMeterReading: 1050,
          isProRataExitMonth: true,
        ),
      );

      // Same month, 1 day occupied out of 31
      expect(breakdown.monthsBilled, 1);
      expect(breakdown.isProRata, true);
      expect(breakdown.exitMonthDays, 15); // Day of month (15th)
      expect(breakdown.daysInExitMonth, 31);
      // Actual: (10000 / 31) * 1 = 322.58
      expect(breakdown.exitMonthRent, closeTo(322.58, 0.1));
      expect(breakdown.exitMonthMaintenance, closeTo(16.13, 0.1));
    });
  });
}

LedgerTransaction _txn(TransactionType type, double amount, DateTime at) =>
    LedgerTransaction(
      transactionId: '${type.name}-${at.millisecondsSinceEpoch}',
      propertyId: 'p1',
      ownerId: 'u1',
      tenantId: 't1',
      tenantName: 'Ravi',
      type: type,
      category: type.defaultCategory,
      amount: amount,
      billingPeriod: '${at.year}-${at.month.toString().padLeft(2, '0')}',
      recordedAt: at,
      createdBy: 'u1',
      createdAt: at,
    );

LedgerTransaction _txnExpense(TransactionType type, double amount, DateTime at) =>
    LedgerTransaction(
      transactionId: '${type.name}-EXPENSE-${at.millisecondsSinceEpoch}',
      propertyId: 'p1',
      ownerId: 'u1',
      tenantId: 't1',
      tenantName: 'Ravi',
      type: type,
      category: TransactionCategory.EXPENSE,
      amount: amount,
      billingPeriod: '${at.year}-${at.month.toString().padLeft(2, '0')}',
      recordedAt: at,
      createdBy: 'u1',
      createdAt: at,
    );
