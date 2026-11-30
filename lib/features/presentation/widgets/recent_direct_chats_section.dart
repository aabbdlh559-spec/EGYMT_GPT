import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/user_model.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/direct_chat_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/user_profile_navigation.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Shows people the user has already opened a private chat with, even if they
/// have not accepted a friend request. Also stores per-user chat pins.
class RecentDirectChatsSection extends StatefulWidget {
  final String uid;
  const RecentDirectChatsSection({Key? key, required this.uid}) : super(key: key);

  @override
  State<RecentDirectChatsSection> createState() => _RecentDirectChatsSectionState();
}

class _RecentDirectChatsSectionState extends State<RecentDirectChatsSection> {
  late final Stream<List<UserEntity>> _recentUsers;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _myProfile;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _myProfile = _db.collection('users').doc(widget.uid).snapshots();
    _recentUsers = _db.collection('directChats')
        .where('members', arrayContains: widget.uid)
        .snapshots()
        .asyncMap((snapshot) async {
      final profile = await _db.collection('users').doc(widget.uid).get();
      final rawPinned = profile.data()?['pinnedChatUids'];
      final pinned = rawPinned is List ? rawPinned.whereType<String>().toSet() : <String>{};
      String otherUid(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
        final members = doc.data()['members'];
        if (members is! List) return '';
        return members.whereType<String>().firstWhere((id) => id != widget.uid, orElse: () => '');
      }
      final ordered = snapshot.docs.toList()
        ..sort((a, b) {
          final ap = pinned.contains(otherUid(a));
          final bp = pinned.contains(otherUid(b));
          if (ap != bp) return ap ? -1 : 1;
          final aTime = a.data()['lastTime'];
          final bTime = b.data()['lastTime'];
          if (aTime is Timestamp && bTime is Timestamp) return bTime.compareTo(aTime);
          if (aTime is Timestamp) return -1;
          if (bTime is Timestamp) return 1;
          return 0;
        });
      final ids = <String>[];
      for (final doc in ordered) {
        final members = doc.data()['members'];
        if (members is! List) continue;
        final other = members.whereType<String>().firstWhere(
          (id) => id != widget.uid,
          orElse: () => '',
        );
        if (other.isNotEmpty && !ids.contains(other)) ids.add(other);
        if (ids.length == 10) break;
      }
      final profiles = await Future.wait(ids.map((id) => _db.collection('users').doc(id).get()));
      return profiles.where((doc) => doc.exists).map<UserEntity>((doc) => UserModel.fromSnapshot(doc)).toList();
    });
  }

  Future<void> _togglePin(String otherUid, bool isPinned) async {
    try {
      await _db.collection('users').doc(widget.uid).update({
        'pinnedChatUids': isPinned
            ? FieldValue.arrayRemove([otherUid])
            : FieldValue.arrayUnion([otherUid]),
      });
      if (mounted) {
        final ar = Localizations.localeOf(context).languageCode == 'ar';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ar ? (isPinned ? 'تم إلغاء تثبيت المحادثة' : 'تم تثبيت المحادثة')
              : (isPinned ? 'Chat unpinned' : 'Chat pinned')),
        ));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.chatActionFailed)),
      );
    }
  }

  void _open(UserEntity user) {
    final l10n = context.l10n;
    final myName = currentUserName(context, widget.uid);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DirectChatPage(
        myUid: widget.uid,
        myName: myName.isEmpty ? l10n.meFallbackName : myName,
        otherUid: user.uid,
        otherName: user.name,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<UserEntity>>(
      stream: _recentUsers,
      builder: (context, recentSnapshot) {
        if (!recentSnapshot.hasData || recentSnapshot.data!.isEmpty) return SizedBox.shrink();
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _myProfile,
          builder: (context, profileSnapshot) {
            final raw = profileSnapshot.data?.data()?['pinnedChatUids'];
            final pinned = raw is List ? raw.whereType<String>().toSet() : <String>{};
            final users = recentSnapshot.data!.toList()
              ..sort((a, b) {
                final ap = pinned.contains(a.uid);
                final bp = pinned.contains(b.uid);
                if (ap != bp) return ap ? -1 : 1;
                return a.name.toLowerCase().compareTo(b.name.toLowerCase());
              });
            final ar = Localizations.localeOf(context).languageCode == 'ar';
            return Container(
              color: egBlack,
              padding: EdgeInsets.only(top: 8, bottom: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text(ar ? 'المحادثات الأخيرة' : 'Recent chats',
                      style: TextStyle(color: egOrange, fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                  for (final user in users)
                    ListTile(
                      dense: true,
                      leading: GestureDetector(
                        onTap: () => openUserProfile(context: context, profileUid: user.uid, currentUid: widget.uid),
                        child: EgymtAvatar(imageUrl: user.profileUrl, avatarIndex: user.avatarIndex, size: 40),
                      ),
                      title: InkWell(
                        onTap: () => openUserProfile(context: context, profileUid: user.uid, currentUid: widget.uid),
                        child: Text(user.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: egText, fontWeight: FontWeight.w600)),
                      ),
                      subtitle: Text(user.customStatus.isEmpty ? context.l10n.userDefaultStatus : user.customStatus,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: egMuted, fontSize: 12)),
                      onTap: () => _open(user),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) => _togglePin(user.uid, value == 'unpin'),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: pinned.contains(user.uid) ? 'unpin' : 'pin',
                            child: Text(ar
                                ? (pinned.contains(user.uid) ? 'إلغاء تثبيت المحادثة' : 'تثبيت المحادثة')
                                : (pinned.contains(user.uid) ? 'Unpin chat' : 'Pin chat')),
                          ),
                        ],
                      ),
                    ),
                  Divider(height: 1, color: egBorder),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
