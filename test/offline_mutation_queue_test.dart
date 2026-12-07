import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentledger/data/repositories/offline_mutation_queue.dart';

void main() {
  group('OfflineMutationQueue', () {
    late SharedPreferences preferences;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      preferences = await SharedPreferences.getInstance();
    });

    test('persists mutations across queue instances', () async {
      final queue = OfflineMutationQueue(preferences: preferences);
      await queue.enqueueBatch(<QueuedFirestoreWrite>[
        const QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.set,
          data: <String, dynamic>{'propertyName': 'Flat 101'},
          merge: true,
        ),
      ]);

      final restored = OfflineMutationQueue(preferences: preferences);
      expect(await restored.pendingCount, 1);
    });

    test('serializes all supported write operations', () {
      const mutation = QueuedFirestoreMutation(writes: <QueuedFirestoreWrite>[
        QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.set,
          data: <String, dynamic>{'name': 'Flat'},
        ),
        QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.update,
        ),
        QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.delete,
        ),
      ]);

      final restored = QueuedFirestoreMutation.fromJson(mutation.toJson());
      expect(
          restored.writes.map((write) => write.operation),
          <QueuedWriteOperation>[
            QueuedWriteOperation.set,
            QueuedWriteOperation.update,
            QueuedWriteOperation.delete,
          ]);
    });
  });
}
