import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:self_host_group_chat_app/features/domain/entities/single_chat_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/direct_chat_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/single_chat_page.dart';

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
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static String? _registeredUid;
  static String? _lastOpenedMessageId;
  static String? _activeChannelType;
  static String? _activeChannelId;
  static StreamSubscription<String>? _tokenRefreshSubscription;
  static StreamSubscription<RemoteMessage>? _foregroundSubscription;
  static StreamSubscription<RemoteMessage>? _openedSubscription;

  static Future<void> initializeLocalNotifications() async {
    if (_localReady) return;

    const androidSettings =
        AndroidInitializationSettings('@drawable/egymt_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await _local.initialize(
      settings,
      onDidReceiveNotificationResponse: _onLocalNotificationTap,
    );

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
        await _openedSubscription?.cancel();
        _openedSubscription = messaging.onMessageOpenedApp.listen((message) {
          _openNotification(uid, message.data);
        });
        _tokenRefreshSubscription = messaging.onTokenRefresh.listen((newToken) {
          _saveToken(uid, newToken).catchError((Object error) {
            print('EGYMT token refresh save failed: $error');
          });
        });
      }

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _openNotification(uid, initialMessage.data);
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

  static void setActiveChat({required String channelType, required String channelId}) {
    _activeChannelType = channelType;
    _activeChannelId = channelId;
  }

  static void clearActiveChat({required String channelType, required String channelId}) {
    if (_activeChannelType == channelType && _activeChannelId == channelId) {
      _activeChannelType = null;
      _activeChannelId = null;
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
        _openedSubscription?.cancel();
        _openedSubscription = null;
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

  static void _onLocalNotificationTap(NotificationResponse response) {
    final uid = _registeredUid;
    final raw = response.payload;
    if (uid == null || raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _openNotification(uid, Map<String, dynamic>.from(decoded));
      }
    } catch (error) {
      print('EGYMT notification payload could not be opened: $error');
    }
  }

  static Future<void> _openNotification(String uid, Map<String, dynamic> data) async {
    final channelType = data['channelType'];
    final channelId = data['channelId'];
    final messageId = data['messageId']?.toString();
    if (channelId is! String || channelId.isEmpty) return;
    if (messageId != null && messageId == _lastOpenedMessageId) return;
    _lastOpenedMessageId = messageId;

    try {
      final db = FirebaseFirestore.instance;
      final userSnapshot = await db.collection('users').doc(uid).get();
      final myName = (userSnapshot.data()?['name'] as String?)?.trim() ?? '';

      if (channelType == 'direct') {
        final chat = await db.collection('directChats').doc(channelId).get();
        final members = List<String>.from(chat.data()?['members'] ?? const <String>[]);
        if (!chat.exists || !members.contains(uid) || members.length != 2) return;
        final otherUid = members.firstWhere((member) => member != uid);
        final other = await db.collection('users').doc(otherUid).get();
        final otherName = (other.data()?['name'] as String?)?.trim() ?? 'مستخدم';
        navigatorKey.currentState?.push(MaterialPageRoute(
          builder: (_) => DirectChatPage(
            myUid: uid,
            myName: myName.isEmpty ? 'أنا' : myName,
            otherUid: otherUid,
            otherName: otherName,
          ),
        ));
      } else if (channelType == 'group') {
        final member = await db.collection('groupChatChannel')
            .doc(channelId).collection('members').doc(uid).get();
        if (!member.exists) return;
        final group = await db.collection('groups').doc(channelId).get();
        if (!group.exists) return;
        final groupName = (group.data()?['groupName'] as String?) ?? 'مجموعة';
        navigatorKey.currentState?.push(MaterialPageRoute(
          builder: (_) => SingleChatPage(
            singleChatEntity: SingleChatEntity(
              username: myName.isEmpty ? 'أنا' : myName,
              groupId: channelId,
              groupName: groupName,
              uid: uid,
            ),
          ),
        ));
      }
    } catch (error) {
      print('EGYMT notification navigation failed: $error');
    }
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    if (_activeChannelType == message.data['channelType'] &&
        _activeChannelId == message.data['channelId']) {
      return;
    }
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
    await _local.show(id, title, body, details, payload: jsonEncode(message.data));
  }
}
