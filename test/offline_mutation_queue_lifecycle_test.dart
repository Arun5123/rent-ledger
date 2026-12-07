import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/app.dart';
import 'package:rentledger/data/repositories/offline_mutation_queue.dart';
import 'package:rentledger/providers/app_providers.dart';

void main() {
  testWidgets('flushes the queue when the app resumes', (tester) async {
    final queue = OfflineMutationQueue();
    var flushes = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          offlineMutationQueueProvider.overrideWithValue(
            _CountingQueue(queue, () => flushes++),
          ),
        ],
        child: const OfflineMutationQueueLifecycle(
          child: SizedBox.shrink(),
        ),
      ),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(flushes, 1);
  });

  testWidgets('rebuilds and flushes the queue when the user changes',
      (tester) async {
    final authenticatedUid = StreamController<String?>.broadcast();
    addTearDown(authenticatedUid.close);
    final queues = <_TrackingQueue>[];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticatedUidProvider.overrideWith(
            (ref) => authenticatedUid.stream,
          ),
          offlineMutationQueueProvider.overrideWith((ref) {
            final queue = _TrackingQueue(
              ref.watch(authenticatedUidProvider).valueOrNull,
            );
            queues.add(queue);
            unawaited(queue.flush());
            return queue;
          }),
        ],
        child: const OfflineMutationQueueLifecycle(
          child: SizedBox.shrink(),
        ),
      ),
    );

    authenticatedUid.add('user-1');
    await tester.pump();
    await tester.pump();

    expect(queues.map((queue) => queue.userId), contains('user-1'));
    expect(
      queues.where((queue) => queue.userId == 'user-1').single.flushes,
      1,
    );
  });
}

class _CountingQueue extends OfflineMutationQueue {
  _CountingQueue(this.delegate, this.onFlush);

  final OfflineMutationQueue delegate;
  final void Function() onFlush;

  @override
  Future<int> flush() {
    onFlush();
    return delegate.flush();
  }
}

class _TrackingQueue extends OfflineMutationQueue {
  _TrackingQueue(String? userId) : super(userId: userId);

  var flushes = 0;

  @override
  Future<int> flush() async {
    flushes++;
    return 0;
  }
}
