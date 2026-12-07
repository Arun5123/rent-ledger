import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/core/widgets/common_widgets.dart';
import 'package:rentledger/data/repositories/offline_mutation_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('shows each failed mutation with its status and retry action',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'offline_mutation_queue:u1': jsonEncode(<Map<String, dynamic>>[
        const QueuedFirestoreMutation(
          id: 'failed-1',
          writes: <QueuedFirestoreWrite>[],
          status: MutationStatus.failed,
          lastError: 'temporarily unavailable',
        ).toJson(),
        const QueuedFirestoreMutation(
          id: 'conflict-1',
          writes: <QueuedFirestoreWrite>[],
          status: MutationStatus.conflict,
          lastError: 'permission denied',
        ).toJson(),
      ]),
    });
    final preferences = await SharedPreferences.getInstance();
    final queue = OfflineMutationQueue(preferences: preferences, userId: 'u1');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: OfflineMutationStatusBanner(queue: queue)),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Failed • failed-1'), findsOneWidget);
    expect(find.textContaining('Conflict • conflict-1'), findsOneWidget);
    expect(find.text('Retry'), findsNWidgets(2));
    expect(find.text('Retry all'), findsOneWidget);
  });
}
