import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/direct_chat_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// In-app message alerts: one entry for each direct chat whose latest message
/// was sent by the other participant. No extra notification collection or
/// broad user-data read is required.
class MessageNotificationsPage extends StatelessWidget {
  final String uid;

  const MessageNotificationsPage({Key? key, required this.uid}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(title: Text(isArabic ? 'الإشعارات' : 'Notifications')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('directChats')
            .where('members', arrayContains: uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return loadErrorView(l10n.errUnknown);
          if (!snapshot.hasData) return EgymtLoading();
          final docs = snapshot.data!.docs.where((doc) {
            final data = doc.data();
            final message = data['lastMessage'];
            return data['lastSenderId'] != uid && message is String && message.trim().isNotEmpty;
          }).toList();
          docs.sort((a, b) {
            final at = a.data()['lastTime'];
            final bt = b.data()['lastTime'];
            final aMillis = at is Timestamp ? at.millisecondsSinceEpoch : 0;
            final bMillis = bt is Timestamp ? bt.millisecondsSinceEpoch : 0;
            return bMillis.compareTo(aMillis);
          });
          if (docs.isEmpty) {
            return EgymtEmptyState(
              icon: Icons.notifications_none,
              message: isArabic ? 'لا توجد رسائل جديدة' : 'No new messages',
            );
          }
          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: egBorder),
            itemBuilder: (context, index) {
              final chat = docs[index];
              final data = chat.data();
              final members = (data['members'] as List?)?.whereType<String>().toList() ?? <String>[];
              final otherUid = members.firstWhere((member) => member != uid, orElse: () => '');
              if (otherUid.isEmpty) return SizedBox.shrink();
              final message = data['lastMessage'] as String;
              return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: FirebaseFirestore.instance.collection('users').doc(otherUid).get(),
                builder: (context, userSnapshot) {
                  final user = userSnapshot.data?.data();
                  final otherName = (user?['name'] as String?)?.trim().isNotEmpty == true
                      ? (user!['name'] as String).trim()
                      : l10n.meFallbackName;
                  return ListTile(
                    leading: EgymtAvatar(imageUrl: user?['profileUrl'] as String?),
                    title: Text(
                      otherName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: egText, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      message,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: egMuted),
                    ),
                    trailing: Icon(Icons.chevron_right, color: egMuted),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DirectChatPage(
                          myUid: uid,
                          myName: currentUserName(context, uid).isEmpty
                              ? l10n.meFallbackName
                              : currentUserName(context, uid),
                          otherUid: otherUid,
                          otherName: otherName,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
