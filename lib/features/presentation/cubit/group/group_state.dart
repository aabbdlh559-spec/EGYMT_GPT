part of 'group_cubit.dart';

abstract class GroupState extends Equatable {
  const GroupState();
}

class GroupInitial extends GroupState {
  @override
  List<Object> get props => [];
}

class GroupFailure extends GroupState {
  @override
  List<Object> get props => [];
}
