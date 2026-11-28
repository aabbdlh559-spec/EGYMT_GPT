import 'package:equatable/equatable.dart';

/// A pending friend request. It exists only while it is pending: accepting,
/// declining or cancelling deletes it, and accepting also creates the friendship.
class FriendRequest extends Equatable {
  final String fromUid;
  final String toUid;
  final DateTime? createdAt;

  const FriendRequest({required this.fromUid, required this.toUid, this.createdAt});

  @override
  List<Object?> get props => [fromUid, toUid, createdAt];
}
