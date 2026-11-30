import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/profile_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/public_user_profile_page.dart';

/// Opens the signed-in user's editable profile, or another user's public profile.
void openUserProfile({
  required BuildContext context,
  required String profileUid,
  required String currentUid,
}) {
  if (profileUid.isEmpty || currentUid.isEmpty) return;
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => profileUid == currentUid
        ? ProfilePage(uid: currentUid, standalone: true)
        : PublicUserProfilePage(profileUid: profileUid, currentUid: currentUid),
  ));
}
