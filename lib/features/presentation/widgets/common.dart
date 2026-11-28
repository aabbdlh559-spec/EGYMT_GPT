import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/user/user_cubit.dart';

/// Opens [widget] as a new route.
void push({required BuildContext context, required Widget widget}) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => widget));
}

/// The signed-in user's own display name, or an empty string while their profile
/// has not loaded (the caller shows a fallback name then).
String currentUserName(BuildContext context, String uid) {
  try {
    final state = context.read<UserCubit>().state;
    if (state is UserLoaded) {
      for (final user in state.users) {
        if (user.uid == uid) return user.name;
      }
    }
  } catch (_) {
    // No UserCubit in this tree (for example in isolated widget tests).
  }
  return '';
}
