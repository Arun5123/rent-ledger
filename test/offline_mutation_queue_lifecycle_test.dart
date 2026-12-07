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
