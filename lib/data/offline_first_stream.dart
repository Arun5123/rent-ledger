import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:rentledger/core/errors/app_exception.dart';

/// Offline-first Firestore stream abstraction.
///
/// Wraps [Query.snapshots()] with consistent error handling and model mapping.
/// Translates platform exceptions ([FirebaseException]) into [AppException]
/// so presentation layers only deal with friendly messages.
///
/// Key design principles:
/// - Consistent error handling across all query streams
/// - Backpressure-safe via growable: false
/// - Minimal surface area; delegates model mapping to callers
/// - Compatible with existing [OfflineMutationQueue] pattern
/// - Testable without Firebase emulators (pure function transforms)
abstract class OfflineFirstStream<T> {
  /// Creates a stream from a Firestore query with standard error handling.
  ///
  /// The returned stream emits [List<T>] converted from each snapshot.
  /// Any [FirebaseException] is translated via [AppException.userMessageOf].
  ///
  /// Callers should handle the stream asynchronously and can use
  /// [AppException] for error states in the UI.
  static Stream<List<T>> fromQuery<T>(
    Query<Map<String, dynamic>> query,
    T Function(DocumentSnapshot<Map<String, dynamic>>) mapper,
  ) {
    return query.snapshots().map(
          (snapshot) =>
              snapshot.docs.map(mapper).toList(growable: false),
        ).handleError(
          (error, stack) {
            // Translate FirebaseExceptions to AppException for consistent UI handling
            if (error is FirebaseException) {
              throw AppException(
                AppException.userMessageOf(error),
                code: error.code,
                cause: error,
              );
            }
            // Re-throw non-Firebase errors as-is
            rethrow;
          },
        );
  }
}
