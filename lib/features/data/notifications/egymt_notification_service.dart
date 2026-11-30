import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Registers this installation for push notifications and displays messages
/// received while EGYMT is in the foreground.
class EgymtNotificationService {
  EgymtNotificationService._();

  static const String _channelId = 'egymt_messages';
  static const String _channelName = 'رسائل EGYMT';
  static const String _channelDescription = 'إشعارات الرسائل الخاصة والجروبات';

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static bool _localReady = false;
  static String? _registeredUid;
  static StreamSubscription<String>? _tokenRefreshSubscription;
  static StreamSubscription<RemoteMessage>? _foregroundSubscription;

  static Future<void> initializeLocalNotifications() async {
    if (_localReady) return;

    const androidSettings =
        AndroidInitializationSettings('@drawable/egymt_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await _local.initialize(settings);

    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDescription,
      importance: Importance.high,
      playSound: true,
    );
    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
    _localReady = true;
  }

  /// Call only after Firebase Authentication has restored/signed in a user.
  static Future<void> initializeForUser(String uid) async {
    try {
      await initializeLocalNotifications();
      final messaging = FirebaseMessaging.instance;
      final permission = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (permission.authorizationStatus == AuthorizationStatus.denied) {
        print('EGYMT notifications: permission denied by user');
        return;
      }

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveToken(uid, token);
      }

      if (_registeredUid != uid) {
        await _tokenRefreshSubscription?.cancel();
        _registeredUid = uid;
        _tokenRefreshSubscription = messaging.onTokenRefresh.listen((newToken) {
          _saveToken(uid, newToken).catchError((Object error) {
            print('EGYMT token refresh save failed: $error');
          });
        });
      }

      _foregroundSubscription ??= FirebaseMessaging.onMessage.listen(
        _showForegroundNotification,
        onError: (Object error) {
          print('EGYMT foreground notification stream failed: $error');
        },
      );
    } catch (error) {
      // Notification setup must never prevent the user from opening the chat app.
      print('EGYMT notification initialization failed: $error');
    }
  }

  static Future<void> unregisterForUser(String uid) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('deviceTokens')
            .doc(token)
            .delete();
      }
      if (_registeredUid == uid) {
        await _tokenRefreshSubscription?.cancel();
        _tokenRefreshSubscription = null;
        _registeredUid = null;
      }
    } catch (error) {
      // Sign-out should still complete if Firestore is temporarily unavailable.
      print('EGYMT token cleanup failed: $error');
    }
  }

  static Future<void> _saveToken(String uid, String token) async {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('deviceTokens')
        .doc(token)
        .set({
      'token': token,
      'platform': Platform.isAndroid ? 'android' : 'ios',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ??
        (message.data['title'] is String ? message.data['title'] as String : 'EGYMT');
    final body = notification?.body ??
        (message.data['body'] is String ? message.data['body'] as String : '');
    if (body.trim().isEmpty) return;

    await initializeLocalNotifications();
    final id = message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        icon: '@drawable/egymt_launcher',
      ),
    );
    await _local.show(id, title, body, details);
  }
}
