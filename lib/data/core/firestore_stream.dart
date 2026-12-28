import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/errors/app_exception.dart';

/// Wraps a Firestore query stream to handle exceptions consistently and map
/// data to domain models.
Stream<T> watchFirestoreStream<T, D>(
  Query<D> query, {
  required T Function(List<QueryDocumentSnapshot<D>> docs) mapper,
}) {
  return query.snapshots().handleError((error) {
    if (error is FirebaseException) {
      throw AppException(
        'Failed to fetch data: ${error.message}',
        code: error.code,
        cause: error,
      );
    }
    throw AppException('An unexpected error occurred.', cause: error);
  }).map((snapshot) => mapper(snapshot.docs));
}
