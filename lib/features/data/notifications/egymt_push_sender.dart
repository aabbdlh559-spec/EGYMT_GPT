import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Requests a server-verified push dispatch after a message has been committed
/// to Firestore. The server checks the stored message and recipient membership;
/// the mobile app never receives Firebase service-account credentials.
class EgymtPushSender {
  EgymtPushSender._();

  static const String _functionUrl =
      'https://fuzlwbctrzzkjxmrbiwl.supabase.co/functions/v1/egymt-notifications';
  static const String _publishableKey =
      'sb_publishable_SpuKT1Mc-Mz9U3F-0m3cyQ_41SiYMBy';

  static Future<void> dispatchMessage({
    required String channelType,
    required String channelId,
    required String messageId,
  }) async {
    try {
      if (channelType != 'direct' && channelType != 'group') return;
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return;

      final response = await http
          .post(
            Uri.parse(_functionUrl),
            headers: {
              'apikey': _publishableKey,
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'channelType': channelType,
              'channelId': channelId,
              'messageId': messageId,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        print('EGYMT push dispatch rejected: ${response.statusCode} ${response.body}');
      }
    } catch (error) {
      // A push failure must never undo or block a message already sent.
      print('EGYMT push dispatch failed: $error');
    }
  }
}
