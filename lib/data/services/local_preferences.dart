import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';

/// Thin typed wrapper over [SharedPreferences] for device-local settings.
///
/// Used for things that must be available before Firestore warms up (first
/// run onboarding, dark mode, notification toggles).
class LocalPreferences {
  LocalPreferences([this._prefs]);

  final SharedPreferences? _prefs;

  static Future<LocalPreferences> load() async =>
      LocalPreferences(await SharedPreferences.getInstance());

  bool get onboardingComplete =>
      _prefs?.getBool(AppConstants.prefOnboardingComplete) ?? false;

  Future<void> setOnboardingComplete(bool value) async =>
      await _setBool(AppConstants.prefOnboardingComplete, value);

  bool get darkMode => _prefs?.getBool(AppConstants.prefDarkMode) ?? false;

  Future<void> setDarkMode(bool value) async =>
      await _setBool(AppConstants.prefDarkMode, value);

  String get currency =>
      _prefs?.getString(AppConstants.prefCurrency) ??
      AppConstants.defaultCurrency;

  Future<void> setCurrency(String value) async =>
      await _setString(AppConstants.prefCurrency, value);

  double get defaultRatePerUnit =>
      _prefs?.getDouble(AppConstants.prefDefaultRatePerUnit) ??
      AppConstants.defaultRatePerUnit;

  Future<void> setDefaultRatePerUnit(double value) async =>
      await _setDouble(AppConstants.prefDefaultRatePerUnit, value);

  bool get notificationsEnabled =>
      _prefs?.getBool(AppConstants.prefNotificationsEnabled) ?? true;

  Future<void> setNotificationsEnabled(bool value) async =>
      await _setBool(AppConstants.prefNotificationsEnabled, value);

  /// Reminder day of month (1, 5, 10, 15 or 30). `0` means reminders are off.
  int get rentReminderDay =>
      _prefs?.getInt(AppConstants.prefRentReminderDay) ?? 1;

  Future<void> setRentReminderDay(int value) async =>
      await _setInt(AppConstants.prefRentReminderDay, value);

  Future<void> clear() async => await _prefs?.clear();

  Future<void> _setBool(String key, bool value) async =>
      await _prefs?.setBool(key, value);

  Future<void> _setString(String key, String value) async =>
      await _prefs?.setString(key, value);

  Future<void> _setDouble(String key, double value) async =>
      await _prefs?.setDouble(key, value);

  Future<void> _setInt(String key, int value) async =>
      await _prefs?.setInt(key, value);
}
