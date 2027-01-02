import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../../domain/models/recurring_transaction_template.dart';
import '../../domain/repositories/repositories.dart';
import 'offline_mutation_queue.dart';
import 'repository_guard.dart';

class FirestoreRecurringTemplateRepository
    implements RecurringTemplateRepository {
  FirestoreRecurringTemplateRepository({
    FirebaseFirestore? firestore,
    OfflineMutationQueue? mutationQueue,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _mutationQueue = mutationQueue ??
            OfflineMutationQueue(
                firestore: firestore ?? FirebaseFirestore.instance);

  final FirebaseFirestore _db;
  final OfflineMutationQueue _mutationQueue;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      _db.collection(FsPaths.recurringTemplatesCol(uid));

  DocumentReference<Map<String, dynamic>> _doc(
    String uid,
    String templateId,
  ) =>
      _db.doc(FsPaths.recurringTemplate(uid, templateId));

  List<RecurringTransactionTemplate> _map(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) =>
      snapshot.docs
          .map((doc) =>
              RecurringTransactionTemplate.fromJson(doc.data()..['id'] = doc.id))
          .toList(growable: false);

  @override
  Stream<List<RecurringTransactionTemplate>> watchTemplates(
    String uid, {
    bool? activeOnly,
  }) {
    Query<Map<String, dynamic>> query = _collection(uid);
    if (activeOnly == true) {
      query = query.where('active', isEqualTo: true);
    }
    return query
        .orderBy('startDate', descending: true)
        .snapshots()
        .map(_map);
  }

  @override
  Stream<List<RecurringTransactionTemplate>> watchTemplatesForProperty(
    String uid,
    String propertyId, {
    bool? activeOnly,
  }) {
    Query<Map<String, dynamic>> query = _collection(uid)
        .where('propertyId', isEqualTo: propertyId);
    if (activeOnly == true) {
      query = query.where('active', isEqualTo: true);
    }
    return query
        .orderBy('startDate', descending: true)
        .snapshots()
        .map(_map);
  }

  @override
  Stream<List<RecurringTransactionTemplate>> watchTemplatesForTenant(
    String uid,
    String tenantId, {
    bool? activeOnly,
  }) {
    Query<Map<String, dynamic>> query = _collection(uid)
        .where('tenantId', isEqualTo: tenantId);
    if (activeOnly == true) {
      query = query.where('active', isEqualTo: true);
    }
    return query
        .orderBy('startDate', descending: true)
        .snapshots()
        .map(_map);
  }

  @override
  Future<RecurringTransactionTemplate?> getTemplate(
    String uid,
    String templateId,
  ) =>
      guardAsync(() async {
        final snapshot = await _doc(uid, templateId).get();
        final data = snapshot.data();
        if (!snapshot.exists || data == null) return null;
        return RecurringTransactionTemplate.fromJson(data..['id'] = templateId);
      });

  @override
  Future<String> createTemplate(
    String uid,
    RecurringTransactionTemplate template,
  ) =>
      guardAsync(() async {
        final reference = _collection(uid).doc();
        final payload = template.toJson()..['id'] = reference.id;
        try {
          await reference.set(payload);
        } catch (error) {
          if (!OfflineMutationQueue.isRetryableError(error)) rethrow;
          await _mutationQueue.enqueueBatch(<QueuedFirestoreWrite>[
            QueuedFirestoreWrite(
              path: reference.path,
              operation: QueuedWriteOperation.set,
              data: payload,
            ),
          ]);
        }
        return reference.id;
      });

  @override
  Future<void> updateTemplate(
    String uid,
    RecurringTransactionTemplate template,
  ) =>
      guardAsync(() async {
        final data = template.toJson()..['updatedAt'] = FieldValue.serverTimestamp();
        final reference = _doc(uid, template.id);
        try {
          await reference.set(data, SetOptions(merge: true));
        } catch (error) {
          if (!OfflineMutationQueue.isRetryableError(error)) rethrow;
          await _mutationQueue.enqueueBatch(<QueuedFirestoreWrite>[
            QueuedFirestoreWrite(
              path: reference.path,
              operation: QueuedWriteOperation.set,
              data: data,
              merge: true,
            ),
          ]);
        }
      });

  @override
  Future<void> updateNextRunDate(
    String uid,
    String templateId,
    DateTime nextRunDate,
  ) =>
      guardAsync(() async {
        final data = <String, dynamic>{
          'nextRunDate': nextRunDate,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        final reference = _doc(uid, templateId);
        try {
          await reference.update(data);
        } catch (error) {
          if (!OfflineMutationQueue.isRetryableError(error)) rethrow;
          await _mutationQueue.enqueueBatch(<QueuedFirestoreWrite>[
            QueuedFirestoreWrite(
              path: reference.path,
              operation: QueuedWriteOperation.update,
              data: data,
            ),
          ]);
        }
      });

  @override
  Future<void> setActive(
    String uid,
    String templateId,
    bool active,
  ) =>
      guardAsync(() async {
        final data = <String, dynamic>{
          'active': active,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        final reference = _doc(uid, templateId);
        try {
          await reference.update(data);
        } catch (error) {
          if (!OfflineMutationQueue.isRetryableError(error)) rethrow;
          await _mutationQueue.enqueueBatch(<QueuedFirestoreWrite>[
            QueuedFirestoreWrite(
              path: reference.path,
              operation: QueuedWriteOperation.update,
              data: data,
            ),
          ]);
        }
      });

  @override
  Future<void> deleteTemplate(String uid, String templateId) =>
      guardAsync(() async {
        final reference = _doc(uid, templateId);
        try {
          await reference.delete();
        } catch (error) {
          if (!OfflineMutationQueue.isRetryableError(error)) rethrow;
          await _mutationQueue.enqueueBatch(<QueuedFirestoreWrite>[
            QueuedFirestoreWrite(
              path: reference.path,
              operation: QueuedWriteOperation.delete,
              data: {},
            ),
          ]);
        }
      });
}
