import 'package:flutter/material.dart';
import 'package:rentledger/domain/repositories/repositories.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/core/theme/app_theme.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/presentation/screens/transactions/transaction_entry_sheet.dart';
import 'package:rentledger/providers/app_providers.dart';
import 'package:rentledger/providers/auth_providers.dart';
import 'package:rentledger/providers/property_providers.dart';
import 'package:rentledger/providers/tenant_providers.dart';
import 'package:rentledger/providers/transaction_providers.dart';

void main() {
  final now = DateTime(2026, 10, 20);

  final property = Property(
    propertyId: 'p1',
    propertyName: 'Flat 101',
    address: '123 Main St',
    city: 'Chennai',
    currentStatus: PropertyStatus.OCCUPIED,
    baseRent: 15000,
    baseMaintenance: 1000,
    createdAt: now,
    updatedAt: now,
  );

  final tenant = Tenant(
    tenantId: 't1',
    propertyId: 'p1',
    ownerId: 'u1',
    name: 'John Doe',
    phone: '9876543210',
    advanceDepositAmount: 15000,
    leaseStartDate: DateTime(2026, 10, 1),
    status: TenantStatus.ACTIVE,
    createdAt: now,
    updatedAt: now,
  );

  final container = ProviderContainer(
    overrides: [
      currentUidProvider.overrideWithValue('u1'),
      currentDateTimeProvider.overrideWithValue(now),
      propertiesProvider.overrideWith((ref) => Stream.value([property])),
      allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
      propertyTenantsProvider('p1').overrideWith((ref) => Stream.value([tenant])),
      propertyTransactionsProvider('p1').overrideWith((ref) => Stream.value([])),
      allTransactionsProvider.overrideWith((ref) => Stream.value([])),
      isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      recentLedgersProvider.overrideWith((ref) => Stream.value([])),
    ],
  );

  testWidgets('TransactionEntrySheet renders for rent payment', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Verify the sheet is displayed - check for the sheet title
    expect(find.text('New entry'), findsOneWidget);
    expect(find.text('Add ledger entry'), findsOneWidget);
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);  // Label is 'Rent'
    expect(find.text('Category: Income'), findsOneWidget);
    expect(find.text('Property'), findsOneWidget);
    expect(find.text('Flat 101'), findsOneWidget);
    expect(find.text('Tenant'), findsOneWidget); // The label
    expect(find.text('Amount'), findsOneWidget);
    expect(find.text('Billing period'), findsOneWidget);
    expect(find.text('Entry date'), findsOneWidget);
    expect(find.text('Payment method'), findsOneWidget);
    expect(find.text('Notes (optional)'), findsOneWidget);
    expect(find.text('Save entry'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('TransactionEntrySheet allows entering rent amount', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Find the amount text field and enter a value
    await tester.enterText(find.byType(TextFormField).first, '15000');
    await tester.pumpAndSettle();

    // Save should be enabled now
    await tester.tap(find.text('Save entry'), warnIfMissed: false);
    await tester.pumpAndSettle();
  });

  testWidgets('TransactionEntrySheet shows EB bill fields when type is Electricity', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Change type to Electricity - tap the Electricity choice chip
    await tester.tap(find.text('Electricity'));
    await tester.pumpAndSettle();

    // Verify EB-specific fields appear
    expect(find.text('Previous reading'), findsOneWidget);
    expect(find.text('Current reading'), findsOneWidget);
    expect(find.text('Rate per unit'), findsOneWidget);
  });

  testWidgets('TransactionEntrySheet shows maintenance fee fields', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Change type to Maintenance
    await tester.tap(find.text('Maintenance'));
    await tester.pumpAndSettle();

    // Verify the category and payment method fields are present
    expect(find.text('Payment method'), findsOneWidget);
    expect(find.text('Notes (optional)'), findsOneWidget);
  });

  testWidgets('TransactionEntrySheet pre-fills billing period with current month', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Verify billing period is displayed (it will show current month like "October 2026")
    expect(find.textContaining('2026'), findsWidgets);
  });

  testWidgets('TransactionEntrySheet allows cancel', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Tap cancel - using the close icon in the app bar
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Sheet should be dismissed, back to the button
    expect(find.text('Open Sheet'), findsOneWidget);
  });

  testWidgets('TransactionEntrySheet for advance received', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Change type to Advance received
    await tester.tap(find.text('Advance received'));
    await tester.pumpAndSettle();

    // Verify the fields
    expect(find.text('Advance received'), findsOneWidget);
    expect(find.text('Tenant'), findsOneWidget);
    expect(find.text('Amount'), findsOneWidget);
  });

  testWidgets('TransactionEntrySheet for property expense', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Change type to Property expense
    await tester.tap(find.text('Property expense'));
    await tester.pumpAndSettle();

    // Verify expense category dropdown appears
    expect(find.text('Expense category'), findsOneWidget);
    // Note: Maintenance might appear twice (as a transaction type and expense category)
    // Just check the expense category is present
  });

  testWidgets('TransactionEntrySheet for water bill', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Change type to Water
    await tester.tap(find.text('Water'));
    await tester.pumpAndSettle();

    // Verify fields for water bill
    expect(find.text('Amount'), findsOneWidget);
    expect(find.text('Tenant'), findsOneWidget);
  });

  testWidgets('TransactionEntrySheet for fee waiver', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionEntrySheet(
                      context,
                      propertyId: 'p1',
                    ),
                    child: const Text('Open Sheet'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Change type to Fee Waiver
    await tester.tap(find.text('Fee Waiver'));
    await tester.pumpAndSettle();

    // Verify waiver specific fields
    expect(find.textContaining('Waiver reason'), findsOneWidget);
  });


testWidgets('Meter photo is only attached after user confirms', (tester) async {
  final pickedBytes = Uint8List.fromList([1, 2, 3, 4]);

  ImagePickerPlatform.instance = _FakeImagePickerPlatform(
    pickedFile: XFile.fromData(pickedBytes, name: 'meter.jpg'),
  );

  // Override storage to return a URL without real upload.
  final container = ProviderContainer(
    overrides: [
      currentUidProvider.overrideWithValue('u1'),
      propertiesProvider.overrideWith((ref) => Stream.value([property])),
      allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
      propertyTenantsProvider('p1').overrideWith((ref) => Stream.value([tenant])),
      propertyTransactionsProvider('p1').overrideWith((ref) => Stream.value([])),
      allTransactionsProvider.overrideWith((ref) => Stream.value([])),
      isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      recentLedgersProvider.overrideWith((ref) => Stream.value([])),
      storageRepositoryProvider.overrideWithValue(_FakeStorageRepository()),
    ],
  );

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showTransactionEntrySheet(
                    context,
                    propertyId: 'p1',
                  ),
                  child: const Text('Open Sheet'),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  await tester.pumpAndSettle();
  await tester.tap(find.text('Open Sheet'));
  await tester.pumpAndSettle();

  expect(find.text('New entry'), findsOneWidget);

  // Switch type to Electricity to reveal the EB + meter photo section.
  await tester.tap(find.text('Electricity'));
  await tester.pumpAndSettle();

  expect(find.text('Previous reading'), findsOneWidget);
  expect(find.text('Attach meter photo (optional)'), findsOneWidget);

  // Tap attach -> source sheet opens; choose gallery.
  await tester.drag(
    find.byType(SingleChildScrollView),
    const Offset(0, -700),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Attach meter photo (optional)'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Choose meter photo from gallery'));
  await tester.pumpAndSettle();

  // Confirmation dialog appears.
  expect(find.text('Confirm'), findsOneWidget);
  expect(
    find.text('Are you sure you want to attach a meter photo?'),
    findsOneWidget,
  );

  // Dismiss with No -> photo must NOT be attached.
  await tester.tap(find.text('No'));
  await tester.pumpAndSettle();

  expect(find.text('Attach meter photo (optional)'), findsOneWidget);
  expect(find.text('Meter photo attached'), findsNothing);

  // Tap attach again and confirm Yes.
  await tester.tap(find.text('Attach meter photo (optional)'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Choose meter photo from gallery'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Yes'));
  await tester.pumpAndSettle();

  // Photo URL is set only after confirmation.
  expect(find.text('Meter photo attached (optional)'), findsOneWidget);
});

}
class _FakeImagePickerPlatform extends ImagePickerPlatform {
  _FakeImagePickerPlatform({this.pickedFile});

  final XFile? pickedFile;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    return pickedFile;
  }
}

class _FakeStorageRepository implements StorageRepository {
  @override
  Future<String> uploadBytes({
    required String path,
    required Uint8List bytes,
    String contentType = 'application/octet-stream',
  }) async {
    return 'https://example.com/meter-photo.jpg';
  }

  @override
  Future<bool> deleteBytes({required String url}) async => true;
}

