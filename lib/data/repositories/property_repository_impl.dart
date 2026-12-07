import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../domain/models/property.dart';
import '../../domain/repositories/repositories.dart';
import 'cascade_deleter.dart';
import 'offline_mutation_queue.dart';
import 'repository_guard.dart';

class FirestorePropertyRepository implements PropertyRepository {
  FirestorePropertyRepository({
    FirebaseFirestore? firestore,
    OfflineMutationQueue? mutationQueue,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _mutationQueue = mutationQueue ??
            OfflineMutationQueue(
                firestore: firestore ?? FirebaseFirestore.instance);

  final FirebaseFirestore _db;
  final OfflineMutationQueue _mutationQueue;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      _db.collection(FsPaths.propertiesCol(uid));

  DocumentReference<Map<String, dynamic>> _doc(String uid, String propertyId) =>
      _db.doc(FsPaths.property(uid, propertyId));

  @override
  Stream<List<Property>> watchProperties(
    String uid, {
    bool includeArchived = false,
  }) {
    Query<Map<String, dynamic>> query = _collection(uid);
    if (!includeArchived) {
      query = query.where('isArchived', isEqualTo: false);
    }
    return query.orderBy('propertyName').snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => Property.fromJson(doc.id, doc.data()))
              .toList(growable: false),
        );
  }

  @override
  Future<Property?> getProperty(String uid, String propertyId) =>
      guardAsync(() async {
        final snapshot = await _doc(uid, propertyId).get();
        final data = snapshot.data();
        if (!snapshot.exists || data == null) return null;
        return Property.fromJson(propertyId, data);
      });

  @override
  Future<String> createProperty(String uid, Property property) =>
      guardAsync(() async {
        final reference = _collection(uid).doc();
        final payload = property.toJson()..['propertyId'] = reference.id;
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
  Future<void> updateProperty(String uid, Property property) =>
      guardAsync(() async {
        final data = property.copyWith(updatedAt: DateTime.now()).toJson();
        final reference = _doc(uid, property.propertyId);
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
  Future<void> setArchived(
    String uid,
    String propertyId,
    bool archived,
  ) =>
      guardAsync(() async {
        final snapshot = await _doc(uid, propertyId).get();
        if (!snapshot.exists) {
          throw const AppException('That property no longer exists.');
        }
        if (archived) {
          final activeTenants = await _collection(uid)
              .doc(propertyId)
              .collection('tenants')
              .where('status', isEqualTo: 'ACTIVE')
              .get();
          if (activeTenants.docs.isNotEmpty) {
            throw const AppException(
              'Exit all active tenants before archiving this property.',
            );
          }
        }
        final data = <String, dynamic>{
          'isArchived': archived,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        try {
          await _doc(uid, propertyId).update(data);
        } catch (error) {
          if (!OfflineMutationQueue.isRetryableError(error)) rethrow;
          await _mutationQueue.enqueueBatch(<QueuedFirestoreWrite>[
            QueuedFirestoreWrite(
              path: _doc(uid, propertyId).path,
              operation: QueuedWriteOperation.update,
              data: data,
            ),
          ]);
        }
      });

  @override
  Future<void> deletePropertyCascade(String uid, String propertyId) =>
      guardAsync(() async {
        final existing = await _doc(uid, propertyId).get();
        if (existing.exists) {
          final activeTenants = await _collection(uid)
              .doc(propertyId)
              .collection('tenants')
              .where('status', isEqualTo: 'ACTIVE')
              .get();
          if (activeTenants.docs.isNotEmpty) {
            throw const AppException(
              'This property still has active tenants. Exit all tenants first.',
            );
          }
        }
        await CascadeDeleter(_db).deleteProperty(uid, propertyId);
      });
}
