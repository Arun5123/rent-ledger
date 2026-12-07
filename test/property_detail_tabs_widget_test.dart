import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/core/theme/app_theme.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/presentation/screens/properties/property_detail_screen.dart';
import 'package:rentledger/presentation/screens/properties/properties_screen.dart';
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
      propertiesProvider.overrideWith((ref) => Stream.value([property])),
      allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
      propertyTenantsProvider('p1').overrideWith((ref) => Stream.value([tenant])),
      propertyTransactionsProvider('p1').overrideWith((ref) => Stream.value([])),
      allTransactionsProvider.overrideWith((ref) => Stream.value([])),
      isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      recentLedgersProvider.overrideWith((ref) => Stream.value([])),
    ],
  );

  testWidgets('PropertyDetailScreen renders Overview tab', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PropertyDetailScreen(propertyId: 'p1'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Check Overview tab is selected by default
    expect(find.text('Flat 101'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('John Doe'), findsOneWidget);
    expect(find.text('Rent & maintenance'), findsOneWidget);
  });

  testWidgets('PropertyDetailScreen switches tabs', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PropertyDetailScreen(propertyId: 'p1'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Switch to Transactions tab
    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();

    // Should show transactions tab content
    expect(find.text('Transactions'), findsOneWidget);

    // Switch to History tab
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();

    // Should show history tab content
    expect(find.text('History'), findsOneWidget);

    // Switch to Documents tab
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();

    // Should show documents tab content
    expect(find.text('Documents'), findsOneWidget);
  });

  testWidgets('PropertyDetailScreen opens transaction entry sheet from FAB', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PropertyDetailScreen(propertyId: 'p1'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Tap FAB to add entry
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    // Should open the transaction entry sheet
    expect(find.text('New entry'), findsOneWidget);
    expect(find.text('Add ledger entry'), findsOneWidget);
  });

  testWidgets('PropertiesScreen renders property list', (tester) async {
    final propertiesList = [
      property.copyWith(currentStatus: PropertyStatus.OCCUPIED),
      Property(
        propertyId: 'p2',
        propertyName: 'Vacant Flat',
        address: '789 Road',
        city: 'Delhi',
        currentStatus: PropertyStatus.VACANT,
        baseRent: 18000,
        baseMaintenance: 1200,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final propertiesContainer = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        propertiesProvider.overrideWith((ref) => Stream.value(propertiesList)),
        archivedPropertiesProvider.overrideWith((ref) => Stream.value(const <Property>[])),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: propertiesContainer,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: PropertiesScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Properties'), findsOneWidget);
    expect(find.text('Flat 101'), findsOneWidget);
    expect(find.text('Vacant Flat'), findsOneWidget);
    expect(find.text('Search by name, address or tenant'), findsOneWidget);
    // Filter chips appear
    expect(find.byType(FilterChip), findsWidgets);
  });

  testWidgets('PropertiesScreen filter by status', (tester) async {
    final propertiesList = [
      property.copyWith(currentStatus: PropertyStatus.OCCUPIED),
      Property(
        propertyId: 'p2',
        propertyName: 'Vacant Flat',
        address: '789 Road',
        city: 'Delhi',
        currentStatus: PropertyStatus.VACANT,
        baseRent: 18000,
        baseMaintenance: 1200,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final propertiesContainer = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        propertiesProvider.overrideWith((ref) => Stream.value(propertiesList)),
        archivedPropertiesProvider.overrideWith((ref) => Stream.value(const <Property>[])),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: propertiesContainer,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: PropertiesScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Find all filter chips and tap the "Vacant" one
    final filterChips = find.byType(FilterChip).evaluate();
    for (final element in filterChips) {
      final chip = element.widget as FilterChip;
      if (chip.label is Text) {
        final text = (chip.label as Text).data ?? '';
        if (text == 'Vacant') {
          await tester.tap(find.byWidget(element.widget));
          await tester.pumpAndSettle();
          break;
        }
      }
    }

    expect(find.text('Vacant Flat'), findsOneWidget);
    expect(find.text('Flat 101'), findsNothing);
  });

  testWidgets('PropertiesScreen search functionality', (tester) async {
    final propertiesList = [
      property.copyWith(currentStatus: PropertyStatus.OCCUPIED),
      Property(
        propertyId: 'p2',
        propertyName: 'Vacant Flat',
        address: '789 Road',
        city: 'Delhi',
        currentStatus: PropertyStatus.VACANT,
        baseRent: 18000,
        baseMaintenance: 1200,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final propertiesContainer = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        propertiesProvider.overrideWith((ref) => Stream.value(propertiesList)),
        archivedPropertiesProvider.overrideWith((ref) => Stream.value(const <Property>[])),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: propertiesContainer,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: PropertiesScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Search for "Flat"
    await tester.enterText(find.byType(TextField).first, 'Flat');
    await tester.pumpAndSettle();

    expect(find.text('Flat 101'), findsOneWidget);
    expect(find.text('Vacant Flat'), findsOneWidget);

    // Search for "101"
    await tester.enterText(find.byType(TextField).first, '101');
    await tester.pumpAndSettle();

    expect(find.text('Flat 101'), findsOneWidget);
    expect(find.text('Vacant Flat'), findsNothing);
  });

  testWidgets('PropertiesScreen add property button', (tester) async {
    final propertiesList = [
      property.copyWith(currentStatus: PropertyStatus.OCCUPIED),
    ];

    final propertiesContainer = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        propertiesProvider.overrideWith((ref) => Stream.value(propertiesList)),
        archivedPropertiesProvider.overrideWith((ref) => Stream.value(const <Property>[])),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: propertiesContainer,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: PropertiesScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Check FAB exists
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.text('Add property'), findsOneWidget);
  });
}
