import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Push for family alerts. The push itself carries no health detail ("You
/// have a new family update."); the app then fetches the alert.
class FamilyPush {
  static const String channelId = 'family_alerts';
  static const String body = 'You have a new family update.';

  final FirebaseMessaging? _fmOverride;
  final FlutterLocalNotificationsPlugin _local;

  FamilyPush({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? local,
  }) : _fmOverride = messaging,
       _local = local ?? FlutterLocalNotificationsPlugin();

  FirebaseMessaging get _fm => _fmOverride ?? FirebaseMessaging.instance;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    channelId,
    'Family alerts',
    description:
        'A short note when your paired family member saves a report '
        'with a result outside its printed range.',
    importance: Importance.high,
  );

  /// Creates the `family_alerts` channel (at start-up) and wires the push
  /// callbacks. [onAlert] runs when a push arrives in the foreground or the
  /// user opens one.
  Future<void> init({required void Function() onAlert}) async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (_) => onAlert(),
    );
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);

    // In the foreground Android shows nothing for an FCM notification, so
    // show the same text locally, then fetch.
    FirebaseMessaging.onMessage.listen((m) {
      unawaited(_showLocal(m.notification?.body ?? body));
      onAlert();
    });
    FirebaseMessaging.onMessageOpenedApp.listen((_) => onAlert());
    if (await _fm.getInitialMessage() != null) onAlert();
  }

  Future<void> _showLocal(String text) => _local.show(
    id: 1,
    title: 'Swaiva',
    body: text,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id,
        _channel.name,
        channelDescription: _channel.description,
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
  );

  /// Android 13+: asked when the user starts pairing, not at launch.
  Future<bool> requestPermission() async {
    try {
      final s = await _fm.requestPermission();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      if (kDebugMode) debugPrint('[Family] permission: ${e.runtimeType}');
      return false;
    }
  }

  Future<String?> token() async {
    try {
      // The function sends to registration tokens (sendEachForMulticast);
      // register()/onRegistered yields an installation id instead (D-030).
      // ignore: deprecated_member_use
      return await _fm.getToken();
    } catch (e) {
      if (kDebugMode) debugPrint('[Family] token: ${e.runtimeType}');
      return null;
    }
  }

  // ignore: deprecated_member_use
  Stream<String> get onTokenRefresh => _fm.onTokenRefresh;
}
