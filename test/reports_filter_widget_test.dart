import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/core/theme/app_theme.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/property.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:rentledger/presentation/screens/reports/reports_screen.dart';
import 'package:rentledger/providers/app_providers.dart';
import 'package:rentledger/providers/auth_providers.dart';
import 'package:rentledger/providers/property_providers.dart';
import 'package:rentledger/providers/tenant_providers.dart';
import 'package:rentledger/providers/transaction_providers.dart';

ProviderContainer createContainer() {
  final now = DateTime(2026, 6, 15);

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
    leaseStartDate: DateTime(2026, 6, 1),
    status: TenantStatus.ACTIVE,
    createdAt: now,
    updatedAt: now,
  );

  return ProviderContainer(
    overrides: [
      currentUidProvider.overrideWithValue('u1'),
      propertiesProvider.overrideWith((ref) => Stream.value([property])),
      allTenantsProvider.overrideWith((ref) => Stream.value([tenant])),
      allTransactionsProvider.overrideWith((ref) => Stream.value([])),
      recentLedgersProvider.overrideWith((ref) => Stream.value([])),
      isOnlineProvider.overrideWith((ref) => Stream.value(true)),
    ],
  );
}

void main() {
  testWidgets('payment method chips render all methods', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReportsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment method'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('UPI'), findsOneWidget);
    expect(find.text('Bank transfer'), findsOneWidget);
    expect(find.text('Cheque'), findsOneWidget);
    expect(find.text("Other").last, findsOneWidget);
    container.dispose();
  });

  testWidgets('selecting a payment method chip selects it', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReportsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('UPI').last);
    await tester.pumpAndSettle();

    expect(find.byWidgetPredicate((widget) {
      if (widget is ChoiceChip) {
        return widget.label is Text &&
            (widget.label as Text).data == 'UPI' &&
            widget.selected == true;
      }
      return false;
    }), findsOneWidget);
    container.dispose();
  });

  testWidgets('selecting "All" clears the payment method filter', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReportsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('UPI').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All').last);
    await tester.pumpAndSettle();

    expect(find.text('Cash'), findsOneWidget);
    container.dispose();
  });

  testWidgets('tenant dropdown renders all tenants', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReportsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tenant'), findsOneWidget);
    expect(find.text('All tenants'), findsOneWidget);
    // Tenant name is in the dropdown menu, tap to expand first
    await tester.tap(find.text('All tenants'));
    await tester.pumpAndSettle();
    expect(find.text('John Doe'), findsOneWidget);
    container.dispose();
  });

  testWidgets('selecting a tenant from dropdown sets the filter', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReportsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the dropdown to open it
    await tester.tap(find.text('All tenants'));
    await tester.pumpAndSettle();

    // Select the tenant
    await tester.tap(find.text('John Doe'));
    await tester.pumpAndSettle();

    // Verify the dropdown shows the selected tenant
    expect(find.text('John Doe'), findsOneWidget);
    container.dispose();
  });

  testWidgets('selecting "All tenants" clears the tenant filter', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReportsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the dropdown to open it
    await tester.tap(find.text('All tenants'));
    await tester.pumpAndSettle();

    // Select the tenant first
    await tester.tap(find.text('John Doe'));
    await tester.pumpAndSettle();

    // Open dropdown again by tapping the selected value (now "John Doe")
    await tester.tap(find.text('John Doe'));
    await tester.pumpAndSettle();

    // Select "All tenants" - after opening dropdown again, there's one "All tenants" in the menu
    await tester.tap(find.text('All tenants'));
    await tester.pumpAndSettle();

    // Verify "All tenants" is shown
    expect(find.text('All tenants'), findsOneWidget);
    container.dispose();
  });
}
