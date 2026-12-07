import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OfflineMutationQueue {
  OfflineMutationQueue({
    FirebaseFirestore? firestore,
    SharedPreferences? preferences,
    this.userId,
  })  : _db = firestore,
        _preferences = preferences == null
            ? SharedPreferences.getInstance()
            : Future<SharedPreferences>.value(preferences);

  static const _storageKeyPrefix = 'offline_mutation_queue';

  final FirebaseFirestore? _db;
  final Future<SharedPreferences> _preferences;
  final String? userId;
  Future<void> _writeLock = Future<void>.value();

  String get _storageKey =>
      '$_storageKeyPrefix:${userId == null || userId!.isEmpty ? 'anonymous' : userId}';

  Future<int> get pendingCount async => (await _read()).length;

  Future<void> enqueueBatch(List<QueuedFirestoreWrite> writes) async {
    if (writes.isEmpty) return;
    await _synchronized(() async {
      final mutations = await _read();
      mutations.add(
        QueuedFirestoreMutation(
          id: _newMutationId(),
          writes: writes,
        ),
      );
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
    return decoded.whereType<Map>().map((mutation) {
      final parsed = QueuedFirestoreMutation.fromJson(
        Map<String, dynamic>.from(mutation),
      );
      return parsed.id.isEmpty ? parsed.copyWith(id: _newMutationId()) : parsed;
    }).toList(growable: true);
  }

  static int _idCounter = 0;

  static String _newMutationId() =>
      '${DateTime.now().toUtc().microsecondsSinceEpoch}-${++_idCounter}';

  Future<void> _save(List<QueuedFirestoreMutation> mutations) async {
    final prefs = await _preferences;
    if (mutations.isEmpty) {
      await prefs.remove(_storageKey);
    } else {
      await prefs.setString(
        _storageKey,
        jsonEncode(
          _encode(mutations.map((mutation) => mutation.toJson()).toList()),
        ),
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
          batch.set(
            reference,
            _decode(write.data),
            SetOptions(merge: write.merge),
          );
        case QueuedWriteOperation.update:
          batch.update(reference, _decode(write.data));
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

  static dynamic _encode(dynamic value) {
    if (value is Timestamp) {
      return <String, dynamic>{
        '__offline_type': 'timestamp',
        'value': value.toDate().toIso8601String(),
      };
    }
    if (value is DateTime) {
      return <String, dynamic>{
        '__offline_type': 'date',
        'value': value.toIso8601String(),
      };
    }
    if (value is FieldValue) {
      return <String, dynamic>{'__offline_type': 'server_timestamp'};
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry(key, _encode(item)));
    }
    if (value is Iterable) return value.map(_encode).toList(growable: false);
    return value;
  }

  static Map<String, dynamic> _decode(Map<String, dynamic> data) {
    dynamic decode(dynamic value) {
      if (value is Map) {
        final type = value['__offline_type'];
        if (type == 'timestamp') {
          return Timestamp.fromDate(
            DateTime.parse(value['value'] as String),
          );
        }
        if (type == 'date') return DateTime.parse(value['value'] as String);
        if (type == 'server_timestamp') return FieldValue.serverTimestamp();
        return value.map((key, item) => MapEntry(key, decode(item)));
      }
      if (value is List) return value.map(decode).toList(growable: false);
      return value;
    }

    return decode(data) as Map<String, dynamic>;
  }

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
        'data': OfflineMutationQueue._encode(data),
        'merge': merge,
      };
}

class QueuedFirestoreMutation {
  const QueuedFirestoreMutation({this.id = '', required this.writes});

  final String id;
  final List<QueuedFirestoreWrite> writes;

  QueuedFirestoreMutation copyWith({String? id}) => QueuedFirestoreMutation(
        id: id ?? this.id,
        writes: writes,
      );

  factory QueuedFirestoreMutation.fromJson(Map<String, dynamic> json) =>
      QueuedFirestoreMutation(
        id: json['id'] as String? ?? '',
        writes: (json['writes'] as List? ?? const [])
            .whereType<Map>()
            .map((write) => QueuedFirestoreWrite.fromJson(
                  Map<String, dynamic>.from(write),
                ))
            .toList(growable: false),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'writes': writes.map((write) => write.toJson()).toList(),
      };
}
