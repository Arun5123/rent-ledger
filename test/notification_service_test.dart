import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/services/notification_service.dart';

void main() {
  test('uses exact alarms when permission is available', () {
    expect(
      NotificationService.scheduleModeFor(exactAlarmsAllowed: true),
      AndroidScheduleMode.exactAllowWhileIdle,
    );
  });

  test('falls back to inexact alarms when exact permission is denied', () {
    expect(
      NotificationService.scheduleModeFor(exactAlarmsAllowed: false),
      AndroidScheduleMode.inexactAllowWhileIdle,
    );
  });
}
