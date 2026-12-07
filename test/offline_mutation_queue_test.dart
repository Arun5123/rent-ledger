import 'package:cloud_firestore/cloud_firestore.dart';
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

    test('serializes dates and server timestamps in write data', () async {
      final queue = OfflineMutationQueue(preferences: preferences);
      final recordedAt = DateTime.utc(2026, 12, 7, 9, 39);

      await queue.enqueueBatch(<QueuedFirestoreWrite>[
        QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.update,
          data: <String, dynamic>{
            'recordedAt': recordedAt,
            'updatedAt': FieldValue.serverTimestamp(),
          },
        ),
      ]);

      final stored = preferences.getString('offline_mutation_queue');
      expect(stored, isNotNull);
      expect(stored, contains('__offline_type'));

      final restored = OfflineMutationQueue(preferences: preferences);
      expect(await restored.pendingCount, 1);
    });

    test('serializes Firestore timestamps used by model payloads', () async {
      final queue = OfflineMutationQueue(preferences: preferences);

      await queue.enqueueBatch(<QueuedFirestoreWrite>[
        QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.set,
          data: <String, dynamic>{
            'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 7)),
          },
        ),
      ]);

      expect(await queue.pendingCount, 1);
      expect(preferences.getString('offline_mutation_queue'),
          contains('timestamp'));
    });
  });
}
