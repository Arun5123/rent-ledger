import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/offline_mutation_queue.dart';
import '../../../providers/app_providers.dart';
import '../../../providers/offline_queue_provider.dart';

/// Lists pending offline mutations and lets the user retry or clear them.
class OfflineQueueScreen extends ConsumerStatefulWidget {
  const OfflineQueueScreen({super.key});

  @override
  ConsumerState<OfflineQueueScreen> createState() =>
      _OfflineQueueScreenState();
}

class _OfflineQueueScreenState extends ConsumerState<OfflineQueueScreen> {
  late Future<List<QueuedFirestoreMutation>> _mutationsFuture;

  @override
  void initState() {
    super.initState();
    _mutationsFuture = _load();
  }

  Future<List<QueuedFirestoreMutation>> _load() {
    return ref.read(offlineMutationQueueProvider).statuses;
  }

  Future<void> _refresh() async {
    setState(() {
      _mutationsFuture = _load();
    });
    await _mutationsFuture;
  }

  Future<void> _retryAll() async {
    await ref.read(offlineQueueProvider).retryFailed();
    await _refresh();
  }

  Future<void> _clearAllErrors() async {
    await ref.read(offlineQueueProvider).clearAllErrors();
    await _refresh();
  }

  Future<void> _retryOne(String mutationId) async {
    await ref.read(offlineQueueProvider).clearError(mutationId);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.watch(offlineQueueProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Offline Queue')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Pending: ${notifier.pendingCount}  '
                    '${notifier.isOnline ? "Online" : "Offline"}',
                  ),
                ),
                TextButton(
                  onPressed: _retryAll,
                  child: const Text('Retry All'),
                ),
                TextButton(
                  onPressed: _clearAllErrors,
                  child: const Text('Clear All'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: FutureBuilder<List<QueuedFirestoreMutation>>(
                future: _mutationsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final mutations = snapshot.data ?? const [];
                  if (mutations.isEmpty) {
                    return ListView(
                      children: const [
                        SizedBox(height: 80),
                        Center(child: Text('No pending mutations')),
                      ],
                    );
                  }
                  return ListView.builder(
                    itemCount: mutations.length,
                    itemBuilder: (context, index) {
                      final mutation = mutations[index];
                      return ListTile(
                        title: Text(
                          mutation.id.isEmpty ? 'Mutation ${index + 1}' : mutation.id,
                        ),
                        subtitle: Text(
                          '${mutation.status.name} • '
                          '${mutation.writes.map((w) => w.path).join(', ')}'
                          '${mutation.lastError == null ? '' : '\n${mutation.lastError}'}',
                        ),
                        isThreeLine: mutation.lastError != null,
                        trailing: IconButton(
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Retry',
                          onPressed: () => _retryOne(mutation.id),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
