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
    propertyId: 'p_multi',
    propertyName: 'Multi Tenant House',
    address: '456 High St',
    city: 'Chennai',
    currentStatus: PropertyStatus.OCCUPIED,
    baseRent: 20000,
    baseMaintenance: 1500,
    createdAt: now,
    updatedAt: now,
  );

  final tenantA = Tenant(
    tenantId: 'ta',
    propertyId: 'p_multi',
    ownerId: 'u1',
    name: 'Tenant A',
    phone: '9876543210',
    advanceDepositAmount: 30000,
    leaseStartDate: DateTime(2026, 10, 1),
    status: TenantStatus.ACTIVE,
    createdAt: now,
    updatedAt: now,
  );

  final tenantB = Tenant(
    tenantId: 'tb',
    propertyId: 'p_multi',
    ownerId: 'u1',
    name: 'Tenant B',
    phone: '9876543211',
    advanceDepositAmount: 25000,
    leaseStartDate: DateTime(2026, 9, 1),
    status: TenantStatus.ACTIVE,
    createdAt: now,
    updatedAt: now,
  );

  testWidgets('PropertyDetailScreen renders multiple active tenants', (tester) async {
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        propertiesProvider.overrideWith((ref) => Stream.value([property])),
        allTenantsProvider.overrideWith((ref) => Stream.value([tenantA, tenantB])),
        propertyTenantsProvider('p_multi').overrideWith((ref) => Stream.value([tenantA, tenantB])),
        propertyTransactionsProvider('p_multi').overrideWith((ref) => Stream.value([])),
        allTransactionsProvider.overrideWith((ref) => Stream.value([])),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
        recentLedgersProvider.overrideWith((ref) => Stream.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PropertyDetailScreen(propertyId: 'p_multi'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Multi Tenant House'), findsWidgets);
    expect(find.text('Tenant A'), findsWidgets);
    expect(find.text('Tenant B'), findsWidgets);
  });

  testWidgets('PropertyDetailScreen shows Add tenant when vacant', (tester) async {
    final vacantProperty = property.copyWith(currentStatus: PropertyStatus.VACANT);

    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        propertiesProvider.overrideWith((ref) => Stream.value([vacantProperty])),
        allTenantsProvider.overrideWith((ref) => Stream.value(const <Tenant>[])),
        propertyTenantsProvider('p_multi').overrideWith((ref) => Stream.value(const <Tenant>[])),
        propertyTransactionsProvider('p_multi').overrideWith((ref) => Stream.value([])),
        allTransactionsProvider.overrideWith((ref) => Stream.value([])),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
        recentLedgersProvider.overrideWith((ref) => Stream.value([])),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PropertyDetailScreen(propertyId: 'p_multi'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('No active tenants'), findsWidgets);
  });

  testWidgets('PropertiesScreen renders without activeTenantId fields', (tester) async {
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

    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        propertiesProvider.overrideWith((ref) => Stream.value(propertiesList)),
        archivedPropertiesProvider.overrideWith((ref) => Stream.value(const <Property>[])),
        isOnlineProvider.overrideWith((ref) => Stream.value(true)),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: PropertiesScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Multi Tenant House'), findsWidgets);
    expect(find.text('Vacant Flat'), findsWidgets);
  });

  testWidgets('Property model roundtrip omits activeTenantId', (tester) async {
    final json = property.toJson();
    expect(json.containsKey('activeTenantId'), isFalse);
    expect(json.containsKey('activeTenantName'), isFalse);

    final parsed = Property.fromJson('p_multi', json);
    expect(parsed.propertyId, 'p_multi');
    expect(parsed.propertyName, 'Multi Tenant House');
    expect(parsed.currentStatus, PropertyStatus.OCCUPIED);
  });
}
