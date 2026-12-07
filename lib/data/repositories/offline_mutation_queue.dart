import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OfflineMutationQueue {
  OfflineMutationQueue({
    FirebaseFirestore? firestore,
    SharedPreferences? preferences,
  })  : _db = firestore,
        _preferences = preferences == null
            ? SharedPreferences.getInstance()
            : Future<SharedPreferences>.value(preferences);

  static const _storageKey = 'offline_mutation_queue';

  final FirebaseFirestore? _db;
  final Future<SharedPreferences> _preferences;
  Future<void> _writeLock = Future<void>.value();

  Future<int> get pendingCount async => (await _read()).length;

  Future<void> enqueueBatch(List<QueuedFirestoreWrite> writes) async {
    if (writes.isEmpty) return;
    await _synchronized(() async {
      final mutations = await _read();
      mutations.add(QueuedFirestoreMutation(writes: writes));
      await _save(mutations);
    });
  }

  Future<int> flush() async {
    final db = _db;
    if (db == null) return 0;
    var flushed = 0;
    await _synchronized(() async {
      final mutations = await _read();
      while (mutations.isNotEmpty) {
        try {
          await _apply(db, mutations.first);
        } on FirebaseException catch (error) {
          if (isRetryableError(error)) break;
          rethrow;
        }
        mutations.removeAt(0);
        flushed++;
        await _save(mutations);
      }
    });
    return flushed;
  }

  Future<List<QueuedFirestoreMutation>> _read() async {
    final raw = (await _preferences).getString(_storageKey);
    if (raw == null || raw.isEmpty) return <QueuedFirestoreMutation>[];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return <QueuedFirestoreMutation>[];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(QueuedFirestoreMutation.fromJson)
        .toList(growable: true);
  }

  Future<void> _save(List<QueuedFirestoreMutation> mutations) async {
    final prefs = await _preferences;
    if (mutations.isEmpty) {
      await prefs.remove(_storageKey);
    } else {
      await prefs.setString(
        _storageKey,
        jsonEncode(mutations.map((mutation) => mutation.toJson()).toList()),
      );
    }
  }

  Future<void> _apply(
    FirebaseFirestore db,
    QueuedFirestoreMutation mutation,
  ) async {
    final batch = db.batch();
    for (final write in mutation.writes) {
      final reference = db.doc(write.path);
      switch (write.operation) {
        case QueuedWriteOperation.set:
          batch.set(reference, write.data, SetOptions(merge: write.merge));
        case QueuedWriteOperation.update:
          batch.update(reference, write.data);
        case QueuedWriteOperation.delete:
          batch.delete(reference);
      }
    }
    await batch.commit();
  }

  static bool isRetryableError(Object error) =>
      error is FirebaseException &&
      const <String>{
        'aborted',
        'deadline-exceeded',
        'network-request-failed',
        'unavailable',
      }.contains(error.code);

  Future<void> _synchronized(Future<void> Function() action) {
    final next = _writeLock.then((_) => action());
    _writeLock = next.catchError((Object _) {});
    return next;
  }
}

enum QueuedWriteOperation { set, update, delete }

class QueuedFirestoreWrite {
  const QueuedFirestoreWrite({
    required this.path,
    required this.operation,
    this.data = const <String, dynamic>{},
    this.merge = false,
  });

  final String path;
  final QueuedWriteOperation operation;
  final Map<String, dynamic> data;
  final bool merge;

  factory QueuedFirestoreWrite.fromJson(Map<String, dynamic> json) =>
      QueuedFirestoreWrite(
        path: json['path'] as String,
        operation:
            QueuedWriteOperation.values.byName(json['operation'] as String),
        data: Map<String, dynamic>.from(json['data'] as Map? ?? const {}),
        merge: json['merge'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'path': path,
        'operation': operation.name,
        'data': data,
        'merge': merge,
      };
}

class QueuedFirestoreMutation {
  const QueuedFirestoreMutation({required this.writes});

  final List<QueuedFirestoreWrite> writes;

  factory QueuedFirestoreMutation.fromJson(Map<String, dynamic> json) =>
      QueuedFirestoreMutation(
        writes: (json['writes'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(QueuedFirestoreWrite.fromJson)
            .toList(growable: false),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'writes': writes.map((write) => write.toJson()).toList(),
      };
}
