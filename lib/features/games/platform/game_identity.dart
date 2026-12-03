import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/user/user_cubit.dart';

import 'game_room.dart';

/// The signed-in user's EGYMT identity as a player. Games never keep their own
/// accounts. Null while the profile is still loading.
GameIdentity? gameIdentityOf(BuildContext context, String uid) {
  try {
    final state = context.read<UserCubit>().state;
    if (state is UserLoaded) {
      for (final user in state.users) {
        if (user.uid == uid && user.name.trim().isNotEmpty) {
          return GameIdentity(
            uid: uid,
            name: user.name,
            avatarIndex: user.avatarIndex,
            profileUrl: user.profileUrl,
            publicId: user.publicId,
          );
        }
      }
    }
  } catch (_) {
    // No UserCubit in this tree (isolated widget tests).
  }
  return null;
}
