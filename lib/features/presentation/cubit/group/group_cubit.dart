import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/create_group_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/join_group_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/update_group_usecase.dart';

part 'group_state.dart';

/// Group write operations (create, join, update). Group LISTS are not loaded
/// here: "My groups", discovery and "Groups I manage" come from `GroupService`,
/// which only reads what the signed-in user is allowed to see.
class GroupCubit extends Cubit<GroupState> {
  final GetCreateGroupUseCase getCreateGroupUseCase;
  final JoinGroupUseCase joinGroupUseCase;
  final UpdateGroupUseCase groupUseCase;

  GroupCubit({
    required this.groupUseCase,
    required this.joinGroupUseCase,
    required this.getCreateGroupUseCase,
  }) : super(GroupInitial());

  Future<void> getCreateGroup({required GroupEntity groupEntity}) async {
    try {
      await getCreateGroupUseCase.call(groupEntity);
      emit(GroupInitial());
    } catch (error) {
      print("Creating group failed: $error");
      emit(GroupFailure());
      rethrow;
    }
  }

  Future<void> joinGroup({required GroupEntity groupEntity}) async {
    try {
      await joinGroupUseCase.call(groupEntity);
    } catch (_) {
      emit(GroupFailure());
      rethrow;
    }
  }

  Future<void> updateGroup({required GroupEntity groupEntity}) async {
    try {
      await groupUseCase.call(groupEntity);
    } catch (_) {
      emit(GroupFailure());
    }
  }
}
