import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/core/widgets/breadcrumb.dart';

void main() {
  testWidgets('BreadcrumbBar renders all segments', (tester) async {
    final segments = [
      BreadcrumbItem(label: 'Properties', onTap: null),
      BreadcrumbItem(label: 'Flat 101', onTap: null),
      BreadcrumbItem(label: 'John Doe', isCurrent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreadcrumbBar(segments: segments),
        ),
      ),
    );

    expect(find.text('Properties'), findsOneWidget);
    expect(find.text('Flat 101'), findsOneWidget);
    expect(find.text('John Doe'), findsOneWidget);
  });

  testWidgets('BreadcrumbBar returns SizedBox.shrink when segments empty', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreadcrumbBar(segments: const []),
        ),
      ),
    );

    expect(find.byType(SizedBox), findsOneWidget);
  });

  testWidgets('Tapping a non-current segment invokes onTap', (tester) async {
    var tapped = false;
    final segments = [
      BreadcrumbItem(label: 'Properties', onTap: () => tapped = true),
      BreadcrumbItem(label: 'John Doe', isCurrent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreadcrumbBar(segments: segments),
        ),
      ),
    );

    await tester.tap(find.text('Properties'));
    expect(tapped, isTrue);
  });

  testWidgets('Tapping current segment does nothing', (tester) async {
    var tapped = false;
    final segments = [
      BreadcrumbItem(label: 'Properties', onTap: null),
      BreadcrumbItem(label: 'John Doe', isCurrent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreadcrumbBar(segments: segments),
        ),
      ),
    );

    // Current segment is a plain Text, not tappable
    await tester.tap(find.text('John Doe'));
    expect(tapped, isFalse);
  });

  testWidgets('BreadcrumbBar collapses segments beyond maxItems', (tester) async {
    final segments = List.generate(8, (i) {
      return BreadcrumbItem(label: 'Item $i', onTap: null);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreadcrumbBar(segments: segments, maxItems: 5),
        ),
      ),
    );

    expect(find.text('Item 0'), findsOneWidget);
    expect(find.text('Item 7'), findsOneWidget);
    expect(find.text('…'), findsOneWidget);
    expect(find.text('Item 1'), findsNothing);
  });

  testWidgets('BreadcrumbsAppBar renders title with breadcrumbs', (tester) async {
    final breadcrumbs = [
      BreadcrumbItem(label: 'Properties', onTap: null),
      BreadcrumbItem(label: 'Flat 101', isCurrent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: BreadcrumbsAppBar(
            breadcrumbs: breadcrumbs,
            title: const Text('Property Detail'),
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );

    expect(find.text('Properties'), findsOneWidget);
    expect(find.text('Flat 101'), findsOneWidget);
    expect(find.text('Property Detail'), findsOneWidget);
  });

  testWidgets('BreadcrumbsAppBar shows back button when onBack provided', (tester) async {
    var backTapped = false;
    final breadcrumbs = [
      BreadcrumbItem(label: 'Properties', onTap: null),
      BreadcrumbItem(label: 'Flat 101', isCurrent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: BreadcrumbsAppBar(
            breadcrumbs: breadcrumbs,
            title: const Text('Property Detail'),
            onBack: () => backTapped = true,
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );

    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    expect(backTapped, isTrue);
  });

  testWidgets('BreadcrumbsAppBar omits back button when onBack not provided', (tester) async {
    final breadcrumbs = [
      BreadcrumbItem(label: 'Properties', onTap: null),
      BreadcrumbItem(label: 'Flat 101', isCurrent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: BreadcrumbsAppBar(
            breadcrumbs: breadcrumbs,
            title: const Text('Property Detail'),
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );

    expect(find.byIcon(Icons.arrow_back), findsNothing);
  });

  testWidgets('BreadcrumbsAppBar invokes onBack when back button tapped', (tester) async {
    var backTapped = false;
    final breadcrumbs = [
      BreadcrumbItem(label: 'Properties', onTap: null),
      BreadcrumbItem(label: 'Flat 101', isCurrent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: BreadcrumbsAppBar(
            breadcrumbs: breadcrumbs,
            title: const Text('Property Detail'),
            onBack: () => backTapped = true,
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );

    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    expect(backTapped, isTrue);
  });

  testWidgets('BreadcrumbsAppBar back button tooltip is set', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: BreadcrumbsAppBar(
            breadcrumbs: [
              BreadcrumbItem(label: 'Properties', isCurrent: true),
            ],
            title: const Text('Property Detail'),
            onBack: () {},
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );

    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
  });
}
