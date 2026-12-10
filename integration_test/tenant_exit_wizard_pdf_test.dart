import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentledger/data/services/export_file_saver.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/presentation/screens/tenants/tenant_exit_wizard_screen.dart';
import 'package:rentledger/providers/app_providers.dart';
import 'package:rentledger/providers/auth_providers.dart';
import 'package:rentledger/providers/property_providers.dart';
import 'package:rentledger/providers/tenant_providers.dart';
import 'package:rentledger/providers/transaction_providers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('generates and saves a PDF from the exit wizard summary',
      (tester) async {
    final now = DateTime(2026, 3, 15);
    final property = Property(
      propertyId: 'p1',
      propertyName: 'Flat 4B',
      address: '12 MG Road',
      city: 'Bengaluru',
      currentStatus: PropertyStatus.OCCUPIED,
      electricityBillingType: ElectricityBillingType.FIXED,
      fixedEbAmount: 500,
      baseRent: 10000,
      createdAt: now,
      updatedAt: now,
    );
    final tenant = Tenant(
      tenantId: 't1',
      propertyId: 'p1',
      ownerId: 'u1',
      name: 'Ravi Sharma',
      phone: '9876543210',
      email: 'ravi@example.com',
      advanceDepositAmount: 20000,
      leaseStartDate: DateTime(2026, 1, 1),
      createdAt: now,
      updatedAt: now,
    );
    final saver = _RecordingExportFileSaver();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('u1'),
          propertiesProvider.overrideWith((ref) => Stream.value([property])),
          propertyTenantsProvider('p1')
              .overrideWith((ref) => Stream.value([tenant])),
          allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
          allTransactionsProvider.overrideWith((ref) => Stream.value([])),
          exportFileSaverProvider.overrideWithValue(saver),
        ],
        child: const MaterialApp(
          home: TenantExitWizardScreen(propertyId: 'p1', tenantId: 't1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var step = 0; step < 2; step++) {
      final scrollPosition =
          tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      scrollPosition.jumpTo(scrollPosition.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue').first);
      await tester.pumpAndSettle();
    }

    final generateButton = find.text('Generate statement PDF').first;
    final scrollPosition =
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    scrollPosition.jumpTo(scrollPosition.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(generateButton, findsOneWidget);
    await tester.tap(generateButton);
    await tester.pumpAndSettle();

    expect(saver.savedFileName, startsWith('exit_statement_Ravi_Sharma_'));
    expect(saver.savedFileName, endsWith('.pdf'));
    expect(saver.savedBytes, isNotNull);
    expect(
      latin1.decode(saver.savedBytes!.sublist(0, 5)),
      equals('%PDF-'),
    );
    expect(saver.sharedFilePath, equals(saver.savedFilePath));
    expect(find.textContaining('Statement generated'), findsOneWidget);
  });
}

class _RecordingExportFileSaver extends ExportFileSaver {
  Uint8List? savedBytes;
  String? savedFileName;
  String? sharedFilePath;

  String get savedFilePath => '/tmp/$savedFileName';

  @override
  Future<String> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    savedFileName = fileName;
    savedBytes = bytes;
    return savedFilePath;
  }

  @override
  Future<void> share({
    required String filePath,
    required String subject,
    String? text,
  }) async {
    sharedFilePath = filePath;
  }
}
