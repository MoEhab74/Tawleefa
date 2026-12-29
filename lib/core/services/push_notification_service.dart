import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/services/notification_navigation_handler.dart';
import 'package:tadbirrah/firebase_options.dart';

/// Top-level background message handler (must be outside any class and annotated
/// with @pragma('vm:entry-point') because Android runs it in a separate isolate).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  debugPrint(
    '📩 Background FCM: ${message.notification?.title} | data: ${message.data}',
  );
}

class PushNotificationService {
  PushNotificationService({
    required LocalNotificationService localNotifications,
    required SupabaseClient supabaseClient,
  })  : _localNotifications = localNotifications,
        _supabaseClient = supabaseClient;

  final LocalNotificationService _localNotifications;
  final SupabaseClient _supabaseClient;
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  bool _isInitialized = false;
  String? _currentToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;

  String get _platform {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  }

  Future<void> init() async {
    if (_isInitialized) return;

    // 1. Request notification permissions
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // 2. Fetch the FCM device token and sync it if a user is already signed in
    // ignore: deprecated_member_use
    _currentToken = await _messaging.getToken();
    debugPrint('🔥 FCM TOKEN: $_currentToken');
    await syncTokenToSupabase();

    // 3. Re-sync automatically whenever Firebase refreshes the token
    // ignore: deprecated_member_use
    _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
      _currentToken = newToken;
      debugPrint('🔄 FCM TOKEN REFRESHED: $newToken');
      unawaited(syncTokenToSupabase(token: newToken));
    });

    // 4. Re-sync automatically on login / sign-up / session restore
    _authSubscription = _supabaseClient.auth.onAuthStateChange.listen((data) {
      if (data.session != null &&
          (data.event == AuthChangeEvent.signedIn ||
              data.event == AuthChangeEvent.initialSession)) {
        unawaited(syncTokenToSupabase());
      }
    });

    // 5. Foreground messages: OS does not auto-display them, so show via LocalNotificationService
    _onMessageSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      if (notification == null) return;

      _localNotifications.showInstant(
        id: message.hashCode,
        title: notification.title ?? '',
        body: notification.body ?? '',
        payload: message.data['payload'] as String?,
      );
    });

    // 6. Background tap: user tapped the notification while the app was in background
    _onMessageOpenedSub =
        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      final payload = message.data['payload'] as String?;
      NotificationNavigationHandler.handlePayload(payload);
    });

    _isInitialized = true;
  }

  /// Saves (or updates) this device's FCM token for the currently signed-in household.
  Future<void> syncTokenToSupabase({String? token}) async {
    try {
      if (_supabaseClient.auth.currentUser == null) return;

      // ignore: deprecated_member_use
      final resolvedToken = token ?? _currentToken ?? await _messaging.getToken();
      if (resolvedToken == null || resolvedToken.isEmpty) return;

      _currentToken = resolvedToken;
      await _supabaseClient.rpc(
        'upsert_device_token',
        params: {
          'p_token': resolvedToken,
          'p_platform': _platform,
        },
      );
      debugPrint('✅ FCM token synced to Supabase ($_platform)');
    } catch (e) {
      debugPrint('⚠️ Failed to sync FCM token to Supabase: $e');
    }
  }

  /// Removes this device's FCM token from Supabase (call BEFORE auth.signOut()).
  Future<void> removeCurrentDeviceToken() async {
    try {
      // ignore: deprecated_member_use
      final resolvedToken = _currentToken ?? await _messaging.getToken();
      if (resolvedToken == null || resolvedToken.isEmpty) return;

      await _supabaseClient
          .from('device_tokens')
          .delete()
          .eq('token', resolvedToken);
      debugPrint('🗑️ FCM token removed from Supabase');
    } catch (e) {
      debugPrint('⚠️ Failed to remove FCM token from Supabase: $e');
    }
  }

  /// 7. Terminated tap: returns the payload if the app was launched from a notification.
  Future<String?> getInitialPayload() async {
    final message = await _messaging.getInitialMessage();
    return message?.data['payload'] as String?;
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _authSubscription?.cancel();
    _onMessageSub?.cancel();
    _onMessageOpenedSub?.cancel();
  }
}