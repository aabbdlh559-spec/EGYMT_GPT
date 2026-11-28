import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/get_update_user_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/get_user_usecase.dart';

part 'user_state.dart';

/// Holds the signed-in user's OWN profile. Other people are never loaded here:
/// friends come from the friends service and discovery results from searches.
class UserCubit extends Cubit<UserState> {
  final GetUserUseCase getUserUseCase;
  final GetUpdateUserUseCase getUpdateUserUseCase;
  StreamSubscription<UserEntity?>? _userSubscription;

  UserCubit({required this.getUserUseCase, required this.getUpdateUserUseCase})
      : super(UserInitial());

  /// Starts listening to the profile of [uid]. `UserLoaded.users` then holds that
  /// one profile (or is empty while the profile document does not exist yet).
  Future<void> loadUser(String uid) async {
    emit(UserLoading());
    await _userSubscription?.cancel();
    _userSubscription = getUserUseCase.call(uid).listen(
      (user) => emit(UserLoaded(users: user == null ? <UserEntity>[] : <UserEntity>[user])),
      onError: (Object error) {
        print("Loading profile failed: $error");
        emit(UserFailure());
      },
    );
  }

  Future<bool> getUpdateUser({required UserEntity user}) async {
    try {
      await getUpdateUserUseCase.call(user);
      return true;
    } catch (error) {
      print("Updating profile failed: $error");
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _userSubscription?.cancel();
    return super.close();
  }
}
