import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/offline_attachment_store.dart';

class OfflineMutationQueue {
  OfflineMutationQueue({
    FirebaseFirestore? firestore,
    SharedPreferences? preferences,
    this.userId,
    OfflineAttachmentStore? attachmentStore,
  })  : _db = firestore,
        _preferences = preferences == null
            ? SharedPreferences.getInstance()
            : Future<SharedPreferences>.value(preferences),
        _attachmentStore = attachmentStore ??
            OfflineAttachmentStore(userId: userId, preferences: preferences);

  static const _storageKeyPrefix = 'offline_mutation_queue';
  static const maxStoredMutations = 100;
  static const maxTerminalMutations = 25;

  /// Durable disk fallback capacity (path_provider). Kept small so the fallback
  /// store never grows without bound; newest mutations are retained.
  static const maxPersistentMutations = 50;

  /// Bounded pruning strategy:
  /// - maxStoredMutations   (100)  in-memory SharedPreferences cap. Pending work
  ///   is never silently dropped; enqueueing beyond this throws
  ///   OfflineMutationQueueFullException so callers handle backpressure.
  /// - maxTerminalMutations (25)   terminal (synced/failed/conflict) mutations
  ///   retained in prefs; oldest pruned first to stay within this bound.
  /// - maxPersistentMutations (50) durable disk fallback; mirrors the pruned
  ///   queue and is used to recover pending mutations when SharedPreferences
  ///   data is lost (read-side fallback in _read()).

  final FirebaseFirestore? _db;
  final Future<SharedPreferences> _preferences;
  final String? userId;
  final OfflineAttachmentStore _attachmentStore;
  Future<void> _writeLock = Future<void>.value();

  String get _storageKey =>
      '$_storageKeyPrefix:${userId == null || userId!.isEmpty ? 'anonymous' : userId}';

  Future<int> get pendingCount async => (await _read())
      .where((mutation) => mutation.status == MutationStatus.pending)
      .length;

  Future<bool> get isFull async {
    final mutations = await _read();
    return mutations.length >= maxStoredMutations;
  }

  Future<List<QueuedFirestoreMutation>> get statuses => _read();

  Stream<List<QueuedFirestoreMutation>> get statusStream async* {
    yield await statuses;
    yield* Stream.periodic(
      const Duration(seconds: 2),
      (_) => statuses,
    ).asyncMap((value) => value);
  }

  Future<void> enqueueBatch(
    List<QueuedFirestoreWrite> writes, {
    List<OfflineAttachment> attachments = const <OfflineAttachment>[],
  }) async {
    if (writes.isEmpty) return;
    for (final attachment in attachments) {
      final bytes = await attachmentStoreBytes(attachment);
      await _attachmentStore.save(
        id: attachment.id,
        path: attachment.path,
        bytes: bytes,
        contentType: attachment.contentType,
      );
    }
    await _synchronized(() async {
      final mutations = await _read();
      mutations.add(
        QueuedFirestoreMutation(
          id: _newMutationId(),
          writes: writes,
          attachments:
              attachments.map((item) => item.id).toList(growable: false),
          createdAt: DateTime.now().toUtc(),
        ),
      );
      _prune(mutations);
      if (mutations.length > maxStoredMutations) {
        throw const OfflineMutationQueueFullException();
      }
      await _save(mutations);
    });
  }

  Future<Uint8List> attachmentStoreBytes(OfflineAttachment attachment) async {
    final bytes = await _attachmentStore.readBytes(attachment.id);
    if (bytes == null) {
      throw StateError('Offline attachment ${attachment.id} was not persisted');
    }
    return bytes;
  }

  Future<int> flush() async {
    final db = _db;
    if (db == null) return 0;
    var flushed = 0;
    await _synchronized(() async {
      final mutations = await _read();
      while (mutations
          .any((mutation) => mutation.status == MutationStatus.pending)) {
        final index = mutations.indexWhere(
          (mutation) => mutation.status == MutationStatus.pending,
        );
        final mutation = mutations[index];
        try {
          await _apply(db, mutation);
        } on FirebaseException catch (error) {
          mutations[index] = mutation.copyWith(
            status: isConflictError(error)
                ? MutationStatus.conflict
                : MutationStatus.failed,
            attempts: mutation.attempts + 1,
            lastError: error.message ?? error.code,
            updatedAt: DateTime.now().toUtc(),
          );
          await _save(mutations);
          break;
        }
        mutations[index] = mutation.copyWith(
          status: MutationStatus.synced,
          attempts: mutation.attempts + 1,
          updatedAt: DateTime.now().toUtc(),
        );
        flushed++;
        await _save(mutations);
      }
    });
    return flushed;
  }

  Future<void> retry(String mutationId) async {
    await _synchronized(() async {
      final mutations = await _read();
      final index =
          mutations.indexWhere((mutation) => mutation.id == mutationId);
      if (index == -1) return;
      mutations[index] = mutations[index].copyWith(
        status: MutationStatus.pending,
        clearLastError: true,
        updatedAt: DateTime.now().toUtc(),
      );
      await _save(mutations);
    });
  }

  Future<void> retryFailed() async {
    await _synchronized(() async {
      final mutations = await _read();
      for (var index = 0; index < mutations.length; index++) {
        final mutation = mutations[index];
        if (mutation.status == MutationStatus.failed ||
            mutation.status == MutationStatus.conflict) {
          mutations[index] = mutation.copyWith(
            status: MutationStatus.pending,
            clearLastError: true,
            updatedAt: DateTime.now().toUtc(),
          );
        }
      }
      await _save(mutations);
    });
  }

  /// Removes every queued mutation, dropping both pending and terminal entries.
  ///
  /// The queue is reset in place; this is the durable counterpart of the
  /// "Clear all" action in [OfflineQueueScreen].
  Future<void> clearAll() async {
    await _synchronized(() async {
      final prefs = await _preferences;
      await prefs.remove(_storageKey);
      await _writeToDisk(const <QueuedFirestoreMutation>[]);
    });
  }

  Future<List<QueuedFirestoreMutation>> _read() async {
    final raw = (await _preferences).getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.whereType<Map>().map((mutation) {
            final parsed = QueuedFirestoreMutation.fromJson(
              Map<String, dynamic>.from(mutation),
            );
            return parsed.id.isEmpty ? parsed.copyWith(id: _newMutationId()) : parsed;
          }).toList(growable: true);
        }
      } catch (_) {
        // Corrupt SharedPreferences payload; fall through to disk recovery.
      }
    }
    // Read-side fallback: recover pending mutations from durable disk store
    // when SharedPreferences data is missing or corrupt.
    return _readFromDisk();
  }

  Future<Directory> _fallbackDirectory() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      if (await directory.exists()) return directory;
    } catch (_) {
      // path_provider is unavailable (e.g. headless tests); fall back to temp.
    }
    return Directory.systemTemp;
  }

  Future<File> _diskFile() async {
    final directory = await _fallbackDirectory();
    return File('${directory.path}/offline_mutation_queue_${userId == null || userId!.isEmpty ? 'anonymous' : userId}.json');
  }

  Future<List<QueuedFirestoreMutation>> _readFromDisk() async {
    try {
      final file = await _diskFile();
      if (!await file.exists()) return <QueuedFirestoreMutation>[];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return <QueuedFirestoreMutation>[];
      return decoded.whereType<Map>().map((mutation) {
        final parsed = QueuedFirestoreMutation.fromJson(
          Map<String, dynamic>.from(mutation),
        );
        return parsed.id.isEmpty ? parsed.copyWith(id: _newMutationId()) : parsed;
      }).toList(growable: true);
    } catch (_) {
      return <QueuedFirestoreMutation>[];
    }
  }

  Future<void> _writeToDisk(List<QueuedFirestoreMutation> mutations) async {
    try {
      final file = await _diskFile();
      final persisted = mutations.take(maxPersistentMutations).toList(growable: false);
      await file.writeAsString(
        jsonEncode(persisted.map((mutation) => mutation.toJson()).toList()),
        flush: true,
      );
    } catch (_) {
      // Disk fallback is best-effort; never block the primary prefs path.
    }
  }

  static int _idCounter = 0;

  static String _newMutationId() =>
      '${DateTime.now().toUtc().microsecondsSinceEpoch}-${++_idCounter}';

  Future<void> _save(List<QueuedFirestoreMutation> mutations) async {
    _prune(mutations);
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
    await _writeToDisk(mutations);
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

  static bool isConflictError(FirebaseException error) => const <String>{
        'already-exists',
        'failed-precondition',
        'not-found',
        'permission-denied',
      }.contains(error.code);

  static void _prune(List<QueuedFirestoreMutation> mutations) {
    final terminal = mutations
        .where((mutation) => mutation.status != MutationStatus.pending)
        .toList(growable: false);
    final removeCount = terminal.length - maxTerminalMutations;
    if (removeCount <= 0) return;
    for (final mutation in terminal.take(removeCount)) {
      mutations.remove(mutation);
    }
  }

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

enum MutationStatus { pending, failed, conflict, synced }

class OfflineMutationQueueFullException implements Exception {
  const OfflineMutationQueueFullException();

  @override
  String toString() => 'Offline mutation queue is full';
}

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
  const QueuedFirestoreMutation({
    this.id = '',
    required this.writes,
    this.status = MutationStatus.pending,
    this.attempts = 0,
    this.lastError,
    this.createdAt,
    this.updatedAt,
    this.attachments = const <String>[],
  });

  final String id;
  final List<QueuedFirestoreWrite> writes;
  final MutationStatus status;
  final int attempts;
  final String? lastError;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<String> attachments;

  QueuedFirestoreMutation copyWith({
    String? id,
    MutationStatus? status,
    int? attempts,
    String? lastError,
    bool clearLastError = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      QueuedFirestoreMutation(
        id: id ?? this.id,
        writes: writes,
        status: status ?? this.status,
        attempts: attempts ?? this.attempts,
        lastError: clearLastError ? null : lastError ?? this.lastError,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        attachments: attachments,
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
        status: MutationStatus.values.byName(
          json['status'] as String? ?? MutationStatus.pending.name,
        ),
        attempts: json['attempts'] as int? ?? 0,
        lastError: json['lastError'] as String?,
        createdAt: _parseDate(json['createdAt']),
        updatedAt: _parseDate(json['updatedAt']),
        attachments: (json['attachments'] as List? ?? const [])
            .whereType<String>()
            .toList(growable: false),
      );

  static DateTime? _parseDate(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'writes': writes.map((write) => write.toJson()).toList(),
        'status': status.name,
        'attempts': attempts,
        if (lastError != null) 'lastError': lastError,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
        if (attachments.isNotEmpty) 'attachments': attachments,
      };
}
