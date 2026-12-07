import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/services/notification_service.dart';
import '../data/services/fcm_service.dart';
import 'app_providers.dart';
import 'auth_providers.dart';
import 'tenant_providers.dart';
import 'transaction_providers.dart';

/// The shared local-notifications service.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService.instance;
});

final fcmServiceProvider = Provider<FcmService>((ref) => FcmService());

final fcmRegistrationProvider = FutureProvider<void>((ref) async {
  if (!ref.watch(authStateProvider).isSignedIn) return;
  await ref.watch(fcmServiceProvider).init();
});

/// (Re)schedules rent-due local notifications whenever the notification
/// toggle, the reminder day or the pending dues change.
final dueReminderSchedulerProvider = FutureProvider<void>((ref) async {
  final service = ref.watch(notificationServiceProvider);
  final profile = ref.watch(userProfileProvider).valueOrNull;
  final preferences = ref.watch(localPreferencesProvider);
  final dues = ref.watch(pendingDuesProvider);

  final enabled =
      profile?.notificationsEnabled ?? preferences.notificationsEnabled;
  final day = profile?.rentReminderDay ?? preferences.rentReminderDay;

  await service.scheduleReminders(
    enabled: enabled,
    reminderDay: day,
    dues: dues,
  );

  // Also schedule tenant-specific overdue reminders
  final tenants = ref.watch(allTenantsProvider).valueOrNull ?? const [];
  await service.scheduleTenantOverdueReminders(
    tenants: tenants,
    dues: dues,
  );
});
