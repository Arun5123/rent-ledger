import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:rentledger/core/utils/formatters.dart';
import 'package:rentledger/domain/models/report.dart';
import 'package:rentledger/domain/models/tenant.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

enum NotificationPermissionState { denied, allowed }

/// Schedules local rent-due reminders so the landlord never misses an
/// unpaid tenant due.
///
/// Reminders are purely local (no server/FCM dependency):
///   * when notifications are enabled and there are pending dues, a
///     "beginning of month" reminder fires at 7:00 AM on the 1st of every
///     month;
///   * when the reminder day is set to `1`, a daily reminder fires at
///     7:00 AM instead;
///   * when the reminder day is `5` / `10` / `15` / `30`, an additional
///     reminder fires on that day of the month at 7:00 AM.
///
/// Tapping a reminder opens the dashboard where the pending dues list lives.
final class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _notificationsAllowed = true;
  bool _exactAlarmsAllowed = true;

  NotificationPermissionState get permissionState => _notificationsAllowed
      ? NotificationPermissionState.allowed
      : NotificationPermissionState.denied;

  /// Invoked when the user taps a due-reminder notification.
  void Function()? onReminderTapped;

  /// Channel id used for all rent-due reminders.
  static const String _channelId = 'rent_dues';
  static const String _channelName = 'Rent due reminders';

  /// Days of month offered in settings; anything else means "no reminder".
  static bool _isReminderDay(int day) =>
      day == 1 || day == 5 || day == 10 || day == 15 || day == 30;

  /// Initializes the plugin and requests notification permissions. Safe to
  /// call multiple times; only the first call does anything.
  Future<bool> init() async {
    if (_initialized) return _notificationsAllowed;
    tz.initializeTimeZones();

    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
      ),
      onDidReceiveNotificationResponse: (details) {
        final payload = details.payload ?? '';
        if (payload.startsWith('dues_')) onReminderTapped?.call();
      },
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final requestedNotifications =
          await android.requestNotificationsPermission();
      final notificationsEnabled = await android.areNotificationsEnabled();
      _notificationsAllowed = permissionGranted(
        requested: requestedNotifications,
        enabled: notificationsEnabled,
      );

      if (_notificationsAllowed) {
        final exactPermission = await android.canScheduleExactNotifications();
        if (exactPermission == false) {
          final requestedExact = await android.requestExactAlarmsPermission();
          _exactAlarmsAllowed = requestedExact ??
              await android.canScheduleExactNotifications() ??
              false;
        } else {
          _exactAlarmsAllowed = exactPermission ?? true;
        }
      } else {
        _exactAlarmsAllowed = false;
      }
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final iosPermission =
        await ios?.requestPermissions(sound: true, alert: true, badge: true);
    if (iosPermission != null) _notificationsAllowed = iosPermission;

    _initialized = true;
    return _notificationsAllowed;
  }

  /// (Re)schedules all due reminders based on the current preference state.
  ///
  /// Call this whenever notifications are toggled, the reminder day changes
  /// or the pending dues change (e.g. from the dashboard).
  Future<void> scheduleReminders({
    required bool enabled,
    required int reminderDay,
    required List<TenantDue> dues,
  }) async {
    await init();
    await _plugin.cancelAll();

    if (!_notificationsAllowed ||
        !enabled ||
        dues.isEmpty ||
        reminderDay == 0) {
      return;
    }

    final total = dues.fold<double>(0, (sum, d) => sum + d.dueAmount);
    final names = dues.map((d) => d.tenantName).take(2).join(', ');
    final more = dues.length > 2 ? ' and ${dues.length - 2} more' : '';
    final body =
        '${dues.length} pending due${dues.length == 1 ? '' : 's'} totaling '
        '${Formatters.currencyShort(total)}$more ($names$more). Tap to review.';
    final title = 'Rent due reminder';

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Reminders for unpaid tenant rents.',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    final now = tz.TZDateTime.now(tz.local);

    if (reminderDay == 1) {
      // Daily at 7:00 AM — covers the start of the month too.
      await _plugin.zonedSchedule(
        1001,
        title,
        body,
        _sevenAm(now, now.day),
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.wallClockTime,
        androidScheduleMode: scheduleMode,
        payload: 'dues_daily',
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return;
    }

    if (_isReminderDay(reminderDay)) {
      // Beginning-of-month reminder (1st at 7:00 AM).
      await _plugin.zonedSchedule(
        1002,
        title,
        body,
        _sevenAm(now, 1),
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.wallClockTime,
        androidScheduleMode: scheduleMode,
        payload: 'dues_month_start',
        matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
      );

      // Reminder on the chosen day of month at 7:00 AM.
      await _plugin.zonedSchedule(
        1003,
        title,
        body,
        _sevenAm(now, reminderDay),
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.wallClockTime,
        androidScheduleMode: scheduleMode,
        payload: 'dues_day_$reminderDay',
        matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
      );
    }
  }

  /// Schedules tenant-specific overdue rent reminders.
  ///
  /// Each tenant with [Tenant.reminderDay] > 0 and pending dues gets a
  /// notification on their configured day at 7:00 AM.
  ///
  /// This method cancels any pending tenant reminders before scheduling new ones,
  /// ensuring reminders reflect current dues status.
  Future<void> scheduleTenantOverdueReminders({
    required List<Tenant> tenants,
    required List<TenantDue> dues,
  }) async {
    await init();
    await _cancelTenantReminders();

    if (!_notificationsAllowed) return;

    final duesByTenantId = {for (final d in dues) d.tenantId: d};

    for (final tenant in tenants) {
      if (!tenant.isActive) continue;
      if (!tenant.hasReminder) continue;

      final due = duesByTenantId[tenant.tenantId];
      if (due == null || due.dueAmount < 0.5) continue;

      final day = tenant.reminderDay;
      if (!_isReminderDay(day)) continue;

      final total = due.dueAmount;
      final body =
          '${tenant.name} owes ${Formatters.currencyShort(total)} for unpaid rent. Tap to review.';
      final title = 'Overdue rent reminder';

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'tenant_overdue_${tenant.tenantId}',
          'Tenant reminders',
          channelDescription: 'Overdue rent reminders for ${tenant.name}.',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );

      final now = tz.TZDateTime.now(tz.local);

      await _plugin.zonedSchedule(
        2000 + tenant.tenantId.hashCode.abs() % 1000,
        title,
        body,
        _sevenAm(now, day),
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.wallClockTime,
        androidScheduleMode: scheduleMode,
        payload: 'tenant_overdue_${tenant.tenantId}',
        matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
      );
    }
  }

  /// Cancels all tenant-specific overdue reminder notifications.
  Future<void> _cancelTenantReminders() async {
    final all = await _plugin.getActiveNotifications();
    for (final notification in all) {
      if (notification.payload?.startsWith('tenant_overdue_') == true) {
        await _plugin.cancel(int.parse(notification.id.toString()));
      }
    }
  }

  /// Uses exact alarms when permitted, otherwise lets Android choose an
  /// inexact delivery time without requiring the special-access permission.
  AndroidScheduleMode get scheduleMode =>
      scheduleModeFor(exactAlarmsAllowed: _exactAlarmsAllowed);

  static bool permissionGranted({
    required bool? requested,
    required bool? enabled,
  }) {
    if (requested == false || enabled == false) return false;
    return requested ?? enabled ?? true;
  }

  static AndroidScheduleMode scheduleModeFor({
    required bool exactAlarmsAllowed,
  }) {
    return exactAlarmsAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  /// 7:00 AM local on [day] of the current month, rolled to the next month if
  /// that time has already passed.
  static tz.TZDateTime _sevenAm(tz.TZDateTime now, int day) {
    final candidate =
        tz.TZDateTime.from(DateTime(now.year, now.month, day, 7, 0), tz.local);
    return candidate.isAfter(now) ? candidate : _sevenAm(_nextMonth(now), day);
  }

  static tz.TZDateTime _nextMonth(tz.TZDateTime now) =>
      tz.TZDateTime.from(DateTime(now.year, now.month + 1), tz.local);
}
