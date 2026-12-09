import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform, debugPrint;


/// Configuration for the Cloud Functions that back FCM operations.
///
/// The function URLs must be provided at build time via `--dart-define` so
/// they stay environment-specific instead of being baked into the client.
///
/// ```sh
/// flutter run \
///   --dart-define=FCM_REMOVE_TOKENS_URL=... \
///   --dart-define=FCM_SEND_REMINDER_URL=...
/// ```
abstract final class FcmConfig {
  static const String _placeholder = 'YOUR_FUNCTION_URL';

  static const String removeTokensUrl = String.fromEnvironment(
    'FCM_REMOVE_TOKENS_URL',
    defaultValue: _placeholder,
  );

  static const String sendReminderUrl = String.fromEnvironment(
    'FCM_SEND_REMINDER_URL',
    defaultValue: _placeholder,
  );

  static bool get isConfigured =>
      removeTokensUrl.isNotEmpty &&
      removeTokensUrl != _placeholder &&
      sendReminderUrl.isNotEmpty &&
      sendReminderUrl != _placeholder;
}

/// Service for managing FCM tokens and sending push notifications.
///
/// Handles token registration, refresh, and cleanup on the Firestore
/// `users/{uid}/devices` collection.
final class FcmService {
  FcmService({
    FirebaseFirestore? firestore,
    FirebaseMessaging? messaging,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _messaging = messaging ?? FirebaseMessaging.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseMessaging _messaging;
  final FirebaseAuth _auth;

  bool _initialized = false;
  bool _notificationsEnabled = false;
  String? _activeUid;
  final Map<String, String> _registeredTokens = {};
  StreamSubscription<User?>? _authSubscription;
  Future<void> _authChangeQueue = Future<void>.value();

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
    _notificationsEnabled = enabled;

    if (enabled) await _registerToken(_auth.currentUser?.uid);

    _setupAuthStateListener();
    if (enabled) _setupTokenRefreshListener();

    _initialized = true;
  }

  /// Checks the current notification permission status.
  /// Returns true if notifications are enabled, false otherwise.
  Future<bool> checkNotificationPermission() async {
    if (kIsWeb) return false;
    
    try {
      final settings = await _messaging.requestPermission(
        alert: false,
        badge: false,
        sound: false,
      );
      final enabled =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      return enabled;
    } catch (e) {
      debugPrint('Failed to check notification permission: $e');
      return false;
    }
  }

  /// Registers the current device's FCM token with Firestore.
  Future<void> _registerToken(String? uid) async {
    final token = await _messaging.getToken();
    if (token == null || uid == null) return;

    await _upsertToken(uid, token);
    _activeUid = uid;
    _registeredTokens[uid] = token;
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
    await _unregisterTokenForUid(_auth.currentUser?.uid);
  }

  Future<void> _unregisterTokenForUid(String? uid) async {
    if (uid == null) return;

    final token = _registeredTokens[uid] ?? await _messaging.getToken();
    if (token == null) {
      _registeredTokens.remove(uid);
      if (_activeUid == uid) _activeUid = null;
      return;
    }

    final query = await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .where('token', isEqualTo: token)
        .get();

    await Future.wait(query.docs.map((doc) => doc.reference.delete()));
    _registeredTokens.remove(uid);
    if (_activeUid == uid) _activeUid = null;
  }

  /// Deletes all device tokens for the given UID from Firestore.
  /// Used when switching accounts or during account deletion.
  Future<void> _deleteAllTokensForUid(String uid) async {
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

  /// Deletes all device tokens for the current user.
  /// Used during account deletion.
  /// Cleans up both local Firestore tokens and server-side FCM tokens.
  Future<void> deleteAllTokens() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    await _deleteAllTokensForUid(uid);
    await _callRemoveAllFcmTokens(uid: uid);

    _registeredTokens.remove(uid);
    if (_activeUid == uid) _activeUid = null;
  }

  /// Deletes all device tokens for a specific UID from Firestore and the FCM server.
  /// Useful for account switching, admin-initiated cleanup, or server-side operations.
  Future<void> deleteAllTokensForUid(String uid) async {
    await _deleteAllTokensForUid(uid);
    await _callRemoveAllFcmTokens(uid: uid);
    if (_activeUid == uid) _activeUid = null;
    _registeredTokens.remove(uid);
  }

  /// Re-checks notification permissions and cleans up FCM tokens if disabled.
  /// Should be called when the app returns to foreground or on permission changes.
  Future<void> syncNotificationPermission() async {
    if (!kIsWeb) {
      final enabled = await checkNotificationPermission();
      if (!_notificationsEnabled && enabled) {
        // Permissions just granted - register token
        final uid = _auth.currentUser?.uid;
        if (uid != null) {
          await _registerToken(uid);
        }
      } else if (_notificationsEnabled && !enabled) {
        // Permissions just revoked - unregister tokens on device and server
        await unregisterToken();
        final uid = _auth.currentUser?.uid;
        if (uid != null) {
          await _callRemoveAllFcmTokens(uid: uid);
        }
      }
      _notificationsEnabled = enabled;
    }
  }

  /// Calls the backend Cloud Function to remove all FCM tokens for a user.
  /// This provides server-side cleanup in addition to local token removal.
  Future<void> _callRemoveAllFcmTokens({required String uid}) async {
    try {
      final idToken = await _auth.currentUser?.getIdToken();
      if (idToken == null) return;

      if (!FcmConfig.isConfigured) {
        debugPrint(
            'removeAllFcmTokens not configured: set FCM_REMOVE_TOKENS_URL via --dart-define');
        return;
      }

      final url = Uri.parse(FcmConfig.removeTokensUrl);
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({
          'data': {
            'dryRun': false,
          },
        }),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final data = (decoded['data'] as Map<String, dynamic>?) ?? decoded;
        final removed = (data['tokensRemoved'] as num?)?.toInt() ?? 0;
        debugPrint('Removed $removed FCM tokens via backend for user $uid');
      } else {
        debugPrint(
            'removeAllFcmTokens HTTP ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      debugPrint('Failed to call removeAllFcmTokens: $e');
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
    final uid = _auth.currentUser?.uid;
    if (uid == null) return false;

    try {
      final idToken = await _auth.currentUser?.getIdToken();
      if (idToken == null) return false;

      if (!FcmConfig.isConfigured) {
        debugPrint(
            'sendRentReminder not configured: set FCM_SEND_REMINDER_URL via --dart-define');
        return false;
      }

      final url = Uri.parse(FcmConfig.sendReminderUrl);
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
    final uid = _auth.currentUser?.uid;
    if (uid == null) return 0;

    try {
      final idToken = await _auth.currentUser?.getIdToken();
      if (idToken == null) return 0;

      if (!FcmConfig.isConfigured) {
        debugPrint(
            'sendRentReminderToAllDevices not configured: set FCM_SEND_REMINDER_URL via --dart-define');
        return 0;
      }

      final url = Uri.parse(FcmConfig.sendReminderUrl);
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
      final uid = _auth.currentUser?.uid;
      if (uid == null) return;

      final previousToken = _registeredTokens[uid];
      if (previousToken != null && previousToken != token) {
        await _deleteTokenDocument(uid, previousToken);
      }
      await _upsertToken(uid, token);
      _activeUid = uid;
      _registeredTokens[uid] = token;
      
      // After token refresh, re-check permissions
      final enabled = await checkNotificationPermission();
      if (_notificationsEnabled != enabled) {
        _notificationsEnabled = enabled;
        if (!enabled) {
          await unregisterToken();
        }
      }
    });
  }

  void _setupAuthStateListener() {
    _authSubscription ??= _auth.authStateChanges().listen((user) {
      _authChangeQueue = _authChangeQueue
          .then((_) => _syncAuthUser(user))
          .catchError((error, stackTrace) {
        debugPrint('Failed to sync FCM account state: $error');
      });
    });
  }

  Future<void> _syncAuthUser(User? user) async {
    final uid = user?.uid;
    if (_activeUid != null && _activeUid != uid) {
      await _deleteAllTokensForUid(_activeUid!);
      _registeredTokens.remove(_activeUid);
    }
    if (uid != null && _initialized && _notificationsEnabled) {
      await _registerToken(uid);
    }
  }

  Future<void> _deleteTokenDocument(String uid, String token) async {
    final query = await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .where('token', isEqualTo: token)
        .get();
    await Future.wait(query.docs.map((doc) => doc.reference.delete()));
  }

  /// Checks if FCM is available (not on web).
  bool get isAvailable => !kIsWeb;
}
