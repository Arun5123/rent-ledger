import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/auth_repository_impl.dart';
import '../data/repositories/cloudinary_storage_repository.dart';
import '../data/repositories/ledger_repository_impl.dart';
import '../data/repositories/property_repository_impl.dart';
import '../data/repositories/recurring_template_repository.dart';
import '../data/repositories/tenant_repository_impl.dart';
import '../data/repositories/transaction_repository_impl.dart';
import '../data/repositories/offline_mutation_queue.dart';
import '../data/repositories/user_repository_impl.dart';
import '../data/services/export_file_saver.dart';
import '../data/services/fcm_service.dart';
import '../data/services/local_preferences.dart';
import '../data/services/report_exporters.dart';
import '../data/services/settlement_statement_pdf.dart';
import '../data/services/tenant_statement_pdf.dart';
import '../data/services/tenant_statement_csv.dart';
import '../domain/models/enums.dart';
import '../domain/repositories/repositories.dart';

/// App-wide device preferences, loaded in `main()` before the UI starts.
///
/// Tests and harnesses that render a consumer without the `main()` override
/// get in-memory defaults instead of hitting an unrecoverable throw.
final localPreferencesProvider = Provider<LocalPreferences>(
  (ref) => LocalPreferences(null),
);

/// Emits `true` while the device has any usable network transport.
///
/// Firestore keeps serving from cache when this is `false`, which is what
/// drives the offline banner.
final isOnlineProvider = StreamProvider<bool>((ref) {
  final connectivity = Connectivity();
  return connectivity.onConnectivityChanged.map(
    (results) => results.any((result) => result != ConnectivityResult.none),
  );
});

// ------------------------------------------------------- device preferences

/// Mirrors the device-local onboarding flag so GoRouter can redirect
/// synchronously on first launch.
class OnboardingStatusNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(localPreferencesProvider).onboardingComplete;

  Future<void> complete() async {
    await ref.read(localPreferencesProvider).setOnboardingComplete(true);
    state = true;
  }
}

/// The "current" date/time used for default values (billing periods, recorded
/// dates, etc.). Defaults to the wall clock but can be overridden in tests so
/// default months are deterministic regardless of the environment clock.
final currentDateTimeProvider = Provider<DateTime>((ref) => DateTime.now());

final onboardingCompleteProvider =
    NotifierProvider<OnboardingStatusNotifier, bool>(
  OnboardingStatusNotifier.new,
);

/// Light/dark preference, seeded from the device and persisted locally.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(localPreferencesProvider).darkMode
      ? ThemeMode.dark
      : ThemeMode.light;

  Future<void> setMode(ThemeMode mode) async {
    await ref
        .read(localPreferencesProvider)
        .setDarkMode(mode == ThemeMode.dark);
    state = mode;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

// ------------------------------------------------------------- repositories

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final authenticatedUidProvider = StreamProvider<String?>((ref) {
  return FirebaseAuth.instance.authStateChanges().map((user) => user?.uid);
});

final offlineMutationQueueProvider = Provider<OfflineMutationQueue>((ref) {
  final queue = OfflineMutationQueue(
    firestore: ref.watch(firestoreProvider),
    userId: ref.watch(authenticatedUidProvider).valueOrNull,
  );
  unawaited(queue.flush());
  ref.listen<AsyncValue<bool>>(isOnlineProvider, (_, next) {
    if (next.valueOrNull == true) unawaited(queue.flush());
  });
  return queue;
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(firestore: ref.watch(firestoreProvider)),
);

final userRepositoryProvider = Provider<UserRepository>(
  (ref) => FirestoreUserRepository(
    firestore: ref.watch(firestoreProvider),
    mutationQueue: ref.watch(offlineMutationQueueProvider),
  ),
);

final propertyRepositoryProvider = Provider<PropertyRepository>(
  (ref) => FirestorePropertyRepository(
    firestore: ref.watch(firestoreProvider),
    mutationQueue: ref.watch(offlineMutationQueueProvider),
  ),
);

final tenantRepositoryProvider = Provider<TenantRepository>(
  (ref) => FirestoreTenantRepository(
    firestore: ref.watch(firestoreProvider),
    mutationQueue: ref.watch(offlineMutationQueueProvider),
  ),
);

final transactionRepositoryProvider = Provider<TransactionRepository>(
  (ref) => FirestoreTransactionRepository(
    firestore: ref.watch(firestoreProvider),
    mutationQueue: ref.watch(offlineMutationQueueProvider),
  ),
);

final ledgerRepositoryProvider = Provider<LedgerRepository>(
  (ref) => FirestoreLedgerRepository(
    firestore: ref.watch(firestoreProvider),
    mutationQueue: ref.watch(offlineMutationQueueProvider),
  ),
);

final recurringTemplateRepositoryProvider = Provider<RecurringTemplateRepository>(
  (ref) => FirestoreRecurringTemplateRepository(
    firestore: ref.watch(firestoreProvider),
    mutationQueue: ref.watch(offlineMutationQueueProvider),
  ),
);


/// Provider for FCM token management service.
final fcmServiceProvider = Provider<FcmService>((ref) => FcmService());

/// Receipts and photos go to Cloudinary, since Cloud Storage needs Blaze.
final storageRepositoryProvider = Provider<StorageRepository>(
  (ref) => CloudinaryStorageRepository(),
);

// ---------------------------------------------------------------- utilities

final exportFileSaverProvider = Provider<ExportFileSaver>(
  (ref) => const ExportFileSaver(),
);



/// Resolves the right exporter for a requested [ExportFormat].
final reportExporterProvider = Provider.family<ReportExporter, ExportFormat>(
  (ref, format) => switch (format) {
    ExportFormat.PDF => const PdfReportExporter(),
    ExportFormat.EXCEL => const ExcelReportExporter(),
    ExportFormat.CSV => const CsvReportExporter(),
  },
);

final settlementStatementBuilderProvider = Provider<SettlementStatementBuilder>(
  (ref) => const SettlementStatementPdfBuilder(),
);

/// Provider for tenant statement PDF builder.
final tenantStatementPdfBuilderProvider = Provider<TenantStatementPdfBuilder>(
  (ref) => const TenantStatementPdfBuilder(),
);

/// Provider for tenant statement CSV exporter.
final tenantStatementCsvExporterProvider = Provider<TenantStatementCsvExporter>(
  (ref) => const TenantStatementCsvExporter(),
);
