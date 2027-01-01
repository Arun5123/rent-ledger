import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentledger/data/repositories/offline_mutation_queue.dart';
import 'package:rentledger/data/services/offline_attachment_store.dart';


Future<void> _clearDiskStore(String userId) async {
  final file = File('${Directory.systemTemp.path}/offline_mutation_queue_$userId.json');
  if (await file.exists()) await file.delete();
}

void main() {
  group('OfflineMutationQueue', () {
    late SharedPreferences preferences;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      preferences = await SharedPreferences.getInstance();
      await _clearDiskStore('u1');
      await _clearDiskStore('u2');
    });

    test('persists mutations across queue instances', () async {
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      await queue.enqueueBatch(<QueuedFirestoreWrite>[
        const QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.set,
          data: <String, dynamic>{'propertyName': 'Flat 101'},
          merge: true,
        ),
      ]);

      final restored = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      expect(await restored.pendingCount, 1);
    });

    test('isolates mutations by authenticated user', () async {
      await OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      ).enqueueBatch(<QueuedFirestoreWrite>[
        const QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.set,
        ),
      ]);

      expect(
        await OfflineMutationQueue(preferences: preferences, userId: 'u1')
            .pendingCount,
        1,
      );
      expect(
        await OfflineMutationQueue(preferences: preferences, userId: 'u2')
            .pendingCount,
        0,
      );
    });

    test('serializes all supported write operations', () {
      const mutation = QueuedFirestoreMutation(
          id: 'mutation-1',
          writes: <QueuedFirestoreWrite>[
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
      expect(restored.id, 'mutation-1');
      expect(
          restored.writes.map((write) => write.operation),
          <QueuedWriteOperation>[
            QueuedWriteOperation.set,
            QueuedWriteOperation.update,
            QueuedWriteOperation.delete,
          ]);
    });

    test('serializes dates and server timestamps in write data', () async {
      final queue =
          OfflineMutationQueue(preferences: preferences, userId: 'u1');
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

      final stored = preferences.getString('offline_mutation_queue:u1');
      expect(stored, isNotNull);
      expect(stored, contains('__offline_type'));
      expect(stored, contains('id'));

      final restored =
          OfflineMutationQueue(preferences: preferences, userId: 'u1');
      expect(await restored.pendingCount, 1);
    });

    test('serializes Firestore timestamps used by model payloads', () async {
      final queue =
          OfflineMutationQueue(preferences: preferences, userId: 'u1');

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
      expect(preferences.getString('offline_mutation_queue:u1'),
          contains('timestamp'));
    });

    test('persists mutation status and retry metadata', () async {
      const mutation = QueuedFirestoreMutation(
        id: 'mutation-1',
        writes: <QueuedFirestoreWrite>[],
        status: MutationStatus.conflict,
        attempts: 2,
        lastError: 'permission denied',
      );

      final restored = QueuedFirestoreMutation.fromJson(mutation.toJson());

      expect(restored.status, MutationStatus.conflict);
      expect(restored.attempts, 2);
      expect(restored.lastError, 'permission denied');
    });

    test('persists compressed attachments before queuing a mutation', () async {
      final store = OfflineAttachmentStore(
        userId: 'u1',
        preferences: preferences,
      );
      await store.save(
        id: 'receipt-1',
        path: 'users/u1/receipts/receipt-1.jpg',
        bytes:
            Uint8List.fromList(List<int>.generate(512, (index) => index % 17)),
        contentType: 'image/jpeg',
      );
      final attachment = (await store.pending).single;
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
        attachmentStore: store,
      );

      await queue.enqueueBatch(
        const <QueuedFirestoreWrite>[
          QueuedFirestoreWrite(
            path: 'users/u1/transactions/t1',
            operation: QueuedWriteOperation.set,
          ),
        ],
        attachments: <OfflineAttachment>[attachment],
      );

      final restored = OfflineAttachmentStore(
        userId: 'u1',
        preferences: preferences,
      );
      expect(await restored.readBytes('receipt-1'),
          Uint8List.fromList(List<int>.generate(512, (index) => index % 17)));
      expect((await queue.statuses).single.attachments, <String>['receipt-1']);
      expect(preferences.getString('offline_attachments:u1'),
          isNot(contains('0, 1, 2')));
    });

    test('records attachment upload retry metadata', () async {
      final store = OfflineAttachmentStore(
        userId: 'u1',
        preferences: preferences,
      );
      await store.save(
        id: 'meter-1',
        path: 'users/u1/meter.jpg',
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
      );

      await store.markAttempt('meter-1', error: 'offline');
      expect((await store.pending).single.attempts, 1);
      expect((await store.pending).single.lastError, 'offline');
      await store.markUploaded('meter-1', 'https://example.test/meter.jpg');
      expect((await store.pending), isEmpty);
    });

    test('bounds the number of pending mutations', () async {
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      const write = QueuedFirestoreWrite(
        path: 'users/u1/properties/p1',
        operation: QueuedWriteOperation.set,
      );

      for (var index = 0;
          index < OfflineMutationQueue.maxStoredMutations;
          index++) {
        await queue.enqueueBatch(<QueuedFirestoreWrite>[write]);
      }

      expect(
        () => queue.enqueueBatch(<QueuedFirestoreWrite>[write]),
        throwsA(isA<OfflineMutationQueueFullException>()),
      );
      expect(await queue.pendingCount, OfflineMutationQueue.maxStoredMutations);
    });

    test('isFull returns true when queue reaches max capacity', () async {
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      const write = QueuedFirestoreWrite(
        path: 'users/u1/properties/p1',
        operation: QueuedWriteOperation.set,
      );

      expect(await queue.isFull, false);

      for (var index = 0;
          index < OfflineMutationQueue.maxStoredMutations;
          index++) {
        await queue.enqueueBatch(<QueuedFirestoreWrite>[write]);
      }

      expect(await queue.isFull, true);
    });

    test('queue has room', () async {
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      const write = QueuedFirestoreWrite(
        path: 'users/u1/properties/p1',
        operation: QueuedWriteOperation.set,
      );

      await queue.enqueueBatch(<QueuedFirestoreWrite>[write]);
      expect(await queue.isFull, false);

      // Add 98 more to reach 99 total (one below max)
      for (var index = 0; index < 98; index++) {
        await queue.enqueueBatch(<QueuedFirestoreWrite>[write]);
      }
      expect(await queue.isFull, false); // 99 items = not full yet

      // Add one more to reach exactly 100 (at max)
      await queue.enqueueBatch(<QueuedFirestoreWrite>[write]);
      expect(await queue.isFull, true); // Now 100 items = full
    });

    test('prunes oldest terminal mutations while retaining pending work',
        () async {
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      final mutations = <QueuedFirestoreMutation>[
        for (var index = 0;
            index < OfflineMutationQueue.maxTerminalMutations + 3;
            index++)
          QueuedFirestoreMutation(
            id: 'terminal-$index',
            writes: const <QueuedFirestoreWrite>[],
            status:
                index.isEven ? MutationStatus.failed : MutationStatus.conflict,
          ),
      ];
      await preferences.setString(
        'offline_mutation_queue:u1',
        jsonEncode(mutations.map((mutation) => mutation.toJson()).toList()),
      );

      await queue.enqueueBatch(const <QueuedFirestoreWrite>[
        QueuedFirestoreWrite(
            path: 'users/u1/properties/p1',
            operation: QueuedWriteOperation.set),
      ]);

      final statuses = await queue.statuses;
      expect(statuses.length, OfflineMutationQueue.maxTerminalMutations + 1);
      expect(statuses.first.id, 'terminal-3');
      expect(statuses.last.status, MutationStatus.pending);
    });

    test('falls back to disk persistence when SharedPreferences data is missing',
        () async {
      await _clearDiskStore('u1');
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      await queue.enqueueBatch(<QueuedFirestoreWrite>[
        const QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.set,
          data: <String, dynamic>{'name': 'Flat 101'},
        ),
      ]);

      // Simulate loss of SharedPreferences data but not the disk store.
      await preferences.remove('offline_mutation_queue:u1');

      final recovered = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      expect(await recovered.pendingCount, 1);
      expect((await recovered.statuses).single.writes.single.data,
          <String, dynamic>{'name': 'Flat 101'});
    });

    test('falls back to disk when SharedPreferences payload is corrupt',
        () async {
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      await queue.enqueueBatch(<QueuedFirestoreWrite>[
        const QueuedFirestoreWrite(
          path: 'users/u1/properties/p1',
          operation: QueuedWriteOperation.set,
        ),
      ]);

      await preferences.setString('offline_mutation_queue:u1', 'not-a-json-list');

      final recovered = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      expect(await recovered.pendingCount, 1);
    });

    test('bounds disk fallback to maxPersistentMutations retaining newest',
        () async {
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      const write = QueuedFirestoreWrite(
        path: 'users/u1/properties/p1',
        operation: QueuedWriteOperation.set,
      );

      for (var index = 0;
          index < OfflineMutationQueue.maxPersistentMutations + 5;
          index++) {
        await queue.enqueueBatch(<QueuedFirestoreWrite>[write]);
      }

      // Directly inspect the persisted disk store via a fresh read after wiping prefs.
      await preferences.remove('offline_mutation_queue:u1');
      final recovered = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      expect(await recovered.pendingCount, OfflineMutationQueue.maxPersistentMutations);
    });

    test('returns empty disk fallback when nothing is persisted',
        () async {
      await _clearDiskStore('u1');
      final queue = OfflineMutationQueue(
        preferences: preferences,
        userId: 'u1',
      );
      expect(await queue.pendingCount, 0);
    });
  });
}
