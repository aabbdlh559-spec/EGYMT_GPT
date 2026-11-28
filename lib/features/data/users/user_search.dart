import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

class UserSearch {
  /// Matches the query anywhere in the name, the 8-digit public ID or the status,
  /// ignoring letter case and surrounding spaces. An empty query returns everyone.
  static List<UserEntity> filter(Iterable<UserEntity> users, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return users.toList();
    return users.where((user) {
      return user.name.toLowerCase().contains(q) ||
          user.publicId.contains(q) ||
          user.status.toLowerCase().contains(q);
    }).toList();
  }
}
