import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform, debugPrint;

/// Service for managing FCM tokens and sending push notifications.
///
/// Handles token registration, refresh, and cleanup on the Firestore
/// `users/{uid}/devices` collection.
final class FcmService {
  FcmService({FirebaseFirestore? firestore, FirebaseMessaging? messaging})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseFirestore _firestore;
  final FirebaseMessaging _messaging;

  bool _initialized = false;

  /// Initializes FCM and requests permission on iOS.
  /// Safe to call multiple times; only the first call does anything.
  Future<void> init() async {
    if (_initialized || kIsWeb) return;

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    final enabled =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;

    if (enabled) {
      await _registerToken();
      _setupTokenRefreshListener();
    }

    _initialized = true;
  }

  /// Registers the current device's FCM token with Firestore.
  Future<void> _registerToken() async {
    final token = await _messaging.getToken();
    if (token == null) return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    await _upsertToken(uid, token);
  }

  /// Updates or creates the token document.
  Future<void> _upsertToken(String uid, String token) async {
    final tokenSnap = await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .where('token', isEqualTo: token)
        .limit(1)
        .get();

    final docData = {
      'token': token,
      'platform': _platformName,
      'createdAt': FieldValue.serverTimestamp(),
      if (tokenSnap.docs.isNotEmpty) 'lastUsedAt': FieldValue.serverTimestamp(),
    };

    if (tokenSnap.docs.isNotEmpty) {
      await tokenSnap.docs.first.reference.update(docData);
    } else {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .add(docData);
    }
  }

  /// Returns the platform name for the device.
  String get _platformName {
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    if (defaultTargetPlatform == TargetPlatform.android) return 'android';
    return 'other';
  }

  /// Removes this device's token from Firestore.
  /// Called when the user logs out or disables notifications.
  Future<void> unregisterToken() async {
    final token = await _messaging.getToken();
    if (token == null) return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final query = await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .where('token', isEqualTo: token)
        .limit(1)
        .get();

    if (query.docs.isNotEmpty) {
      await query.docs.first.reference.delete();
    }
  }

  /// Deletes all device tokens for the current user.
  /// Used during account deletion.
  Future<void> deleteAllTokens() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final batch = _firestore.batch();
    final devices = await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .get();

    for (final doc in devices.docs) {
      batch.delete(doc.reference);
    }

    if (devices.docs.isNotEmpty) {
      await batch.commit();
    }
  }

  /// Sends an immediate rent reminder notification via Cloud Functions.
  /// Uses HTTP callable endpoint for compatibility.
  Future<bool> sendRentReminder({
    required String tenantId,
    required String propertyId,
    required double amount,
    String? period,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;

    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null) return false;

      final url = Uri.parse(
          'https://us-central1-rentledger-prod-a1b2c.cloudfunctions.net/sendFcmRentReminder');

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({
          'data': {
            'tenantId': tenantId,
            'propertyId': propertyId,
            'amount': amount,
            'period': period,
          },
        }),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final data = (decoded['data'] as Map<String, dynamic>?) ?? decoded;
        return data['success'] == true;
      }
      debugPrint(
          'FCM rent reminder HTTP ${response.statusCode}: ${response.body}');
      return false;
    } catch (e) {
      debugPrint('Failed to send rent reminder: $e');
      return false;
    }
  }

  /// Sends rent reminders to all devices for a tenant.
  /// Useful for broadcasting to multiple registered devices.
  Future<int> sendRentReminderToAllDevices({
    required String tenantId,
    required String propertyId,
    required double amount,
    String? period,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return 0;

    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null) return 0;

      final url = Uri.parse(
          'https://us-central1-rentledger-prod-a1b2c.cloudfunctions.net/sendFcmRentReminder');

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({
          'data': {
            'tenantId': tenantId,
            'propertyId': propertyId,
            'amount': amount,
            'period': period,
            'broadcast': true,
          },
        }),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final data = (decoded['data'] as Map<String, dynamic>?) ?? decoded;
        return (data['notificationsSent'] as num?)?.toInt() ?? 0;
      }
      debugPrint(
          'FCM batch reminder HTTP ${response.statusCode}: ${response.body}');
      return 0;
    } catch (e) {
      debugPrint('Failed to send batch rent reminder: $e');
      return 0;
    }
  }

  /// Sets up listener for token refresh events.
  void _setupTokenRefreshListener() {
    _messaging.onTokenRefresh.listen((token) async {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      await _upsertToken(uid, token);
    });
  }

  /// Checks if FCM is available (not on web).
  bool get isAvailable => !kIsWeb;
}
