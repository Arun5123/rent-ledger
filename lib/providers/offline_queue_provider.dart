import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/offline_mutation_queue.dart';
import '../providers/app_providers.dart';

/// Exposes the offline mutation queue status and operations.
///
/// Provides:
/// - [pendingCount]: number of pending mutations waiting to sync
/// - [isOnline]: whether the device has network connectivity
/// - [retryFailed]: retry all failed/conflict mutations
/// - [clearError]: clear the last error from a specific mutation by ID
/// - [clearAllErrors]: clear errors from all mutations
/// - [clearAll]: remove all queued mutations
final offlineQueueProvider = Provider<OfflineQueueNotifier>((ref) {
  return OfflineQueueNotifier();
});

/// Notifier that exposes queue status and operations.
class OfflineQueueNotifier extends Notifier<OfflineQueueState> {
  @override
  OfflineQueueState build() {
    // Set up online listener automatically - Riverpod calls build() once
    // when the notifier is created, ensuring the listener is always active.
    _listenToOnlineChanges();

    // Initialize pending count from the queue - this ensures pendingCount
    // is never 0 when there are actual pending mutations.
    final initialCount = _initPendingCount();
    
    return OfflineQueueState(
      queue: ref.read(offlineMutationQueueProvider),
      isOnline: ref.watch(isOnlineProvider).valueOrNull ?? false,
      pendingCount: initialCount,
    );
  }

  void _listenToOnlineChanges() {
    ref.listen<AsyncValue<bool>>(isOnlineProvider, (previous, next) {
      if (next.valueOrNull == true) {
        unawaited(ref.read(offlineMutationQueueProvider).flush());
      }
    });
  }

  Future<int> _initPendingCount() async {
    final count = await ref.read(offlineMutationQueueProvider).pendingCount;
    return count;
  }

  /// Number of pending mutations waiting to sync.
  ///
  /// Returns the pending count from the underlying [OfflineMutationQueue].
  int get pendingCount => state.pendingCount;

  /// Whether the device has network connectivity.
  bool get isOnline => ref.watch(isOnlineProvider).valueOrNull ?? false;

  /// Retry all failed/conflict mutations.
  Future<void> retryFailed() async {
    await ref.read(offlineMutationQueueProvider).retryFailed();
    final count = await ref.read(offlineMutationQueueProvider).pendingCount;
    state = state.copyWith(
      pendingCount: count,
    );
  }

  /// Clear the last error from a specific mutation by ID.
  Future<void> clearError(String mutationId) async {
    await ref.read(offlineMutationQueueProvider).retry(mutationId);
    final count = await ref.read(offlineMutationQueueProvider).pendingCount;
    state = state.copyWith(
      pendingCount: count,
    );
  }

  /// Clear errors from all mutations.
  Future<void> clearAllErrors() async {
    await ref.read(offlineMutationQueueProvider).retryFailed();
    final count = await ref.read(offlineMutationQueueProvider).pendingCount;
    state = state.copyWith(
      pendingCount: count,
    );
  }

  /// Clear all queued mutations.
  ///
  /// This discards every mutation in the queue (pending and terminal). Use
  /// [clearAllErrors] when the intent is only to retry failed/conflict work.
  Future<void> clearAll() async {
    await ref.read(offlineMutationQueueProvider).clearAll();
    state = state.copyWith(pendingCount: 0);
  }
}

/// State holder for the offline queue notifier.
class OfflineQueueState {
  final OfflineMutationQueue queue;
  final bool isOnline;
  final int pendingCount;

  OfflineQueueState({
    required this.queue,
    required this.isOnline,
    required this.pendingCount,
  });

  OfflineQueueState copyWith({
    OfflineMutationQueue? queue,
    bool? isOnline,
    int? pendingCount,
  }) {
    return OfflineQueueState(
      queue: queue ?? this.queue,
      isOnline: isOnline ?? this.isOnline,
      pendingCount: pendingCount ?? this.pendingCount,
    );
  }
}
