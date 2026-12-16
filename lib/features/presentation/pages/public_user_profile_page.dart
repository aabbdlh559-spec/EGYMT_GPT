import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/direct_chat_page.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';

/// Public profile opened by tapping a member's avatar/name in a group message.
class PublicUserProfilePage extends StatelessWidget {
  final String profileUid;
  final String currentUid;

  const PublicUserProfilePage({
    Key? key,
    required this.profileUid,
    required this.currentUid,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final userRef = FirebaseFirestore.instance.collection('users').doc(profileUid);
    final blockedRef = FirebaseFirestore.instance
        .collection('users').doc(currentUid).collection('blocked').doc(profileUid);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.profileTitle)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userRef.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return EgymtEmptyState(
              icon: Icons.cloud_off,
              message: l10n.profileLoadFailed,
            );
          }
          if (!snapshot.hasData) return EgymtLoading();
          final data = snapshot.data!.data();
          if (data == null) {
            return EgymtEmptyState(
              icon: Icons.person_off_outlined,
              message: l10n.profileUnavailable,
            );
          }

          final name = (data['name'] as String? ?? '').trim();
          final rawStatus = (data['status'] as String? ?? '').trim();
          final status = rawStatus == UserEntity.legacyDefaultStatus ? '' : rawStatus;
          final publicId = (data['publicId'] as String? ?? '').trim();
          final imageUrl = data['profileUrl'] as String?;
          final avatarIndex = data['avatarIndex'] is int ? data['avatarIndex'] as int : null;
          final displayName = name.isEmpty ? l10n.profileDefaultUser : name;

          return ListView(
            padding: EdgeInsets.all(20),
            children: [
              SizedBox(height: 12),
              Center(child: EgymtAvatar(imageUrl: imageUrl, avatarIndex: avatarIndex, cacheKey: profileUid, size: 104)),
              SizedBox(height: 14),
              Text(
                displayName,
                textAlign: TextAlign.center,
                style: TextStyle(color: egText, fontSize: 22, fontWeight: FontWeight.w700),
              ),
              if (publicId.isNotEmpty) ...[
                SizedBox(height: 6),
                Text(
                  '${l10n.profileIdLabel}: $publicId',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: egMuted, fontSize: 13),
                ),
              ],
              SizedBox(height: 22),
              EgymtCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.profileBioStatus,
                      style: TextStyle(color: egMuted, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    SizedBox(height: 10),
                    Text(
                      status.isEmpty
                          ? l10n.profileNoBio
                          : status,
                      style: TextStyle(color: egText, fontSize: 15, height: 1.6),
                    ),
                  ],
                ),
              ),
              if (profileUid != currentUid) ...[
                SizedBox(height: 16),
                EgymtButton(
                  label: l10n.profileMessage,
                  onTap: () async {
                    try {
                      final block = await blockedRef.get();
                      if (block.exists) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(l10n.profileUnblockFirst),
                          ));
                        }
                        return;
                      }
                      final myDoc = await FirebaseFirestore.instance
                          .collection('users').doc(currentUid).get();
                      if (!context.mounted) return;
                      final myName = (myDoc.data()?['name'] as String? ?? '').trim();
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => DirectChatPage(
                          myUid: currentUid,
                          myName: myName.isEmpty ? l10n.profileDefaultUser : myName,
                          otherUid: profileUid,
                          otherName: displayName,
                        ),
                      ));
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(l10n.profileOpenChatError),
                        ));
                      }
                    }
                  },
                ),
                SizedBox(height: 10),
                StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: blockedRef.snapshots(),
                  builder: (context, blockedSnapshot) {
                    final isBlocked = blockedSnapshot.data?.exists == true;
                    return OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: egError,
                        side: BorderSide(color: egError.withOpacity(0.6)),
                        padding: EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: Icon(isBlocked ? Icons.lock_open_outlined : Icons.block),
                      label: Text(isBlocked
                          ? l10n.profileUnblockMessages
                          : l10n.profileBlockMessages),
                      onPressed: blockedSnapshot.hasError || !blockedSnapshot.hasData
                          ? null
                          : () async {
                              try {
                                if (isBlocked) {
                                  await blockedRef.delete();
                                } else {
                                  await blockedRef.set({
                                    'blockedUid': profileUid,
                                    'createdAt': FieldValue.serverTimestamp(),
                                  });
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                    content: Text(isBlocked ? l10n.profileUnblockError : l10n.profileBlockError),
                                  ));
                                }
                              }
                            },
                    );
                  },
                ),
                SizedBox(height: 8),
                Text(
                  l10n.profileBlockDescription,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: egMuted, fontSize: 12, height: 1.5),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
