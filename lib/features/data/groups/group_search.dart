import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

class GroupSearch {
  /// Matches a query anywhere in the group name, ignoring letter case and
  /// surrounding whitespace. An empty query returns every group.
  static List<GroupEntity> filter(
    Iterable<GroupEntity> groups,
    String query,
  ) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return groups.toList();
    return groups
        .where((group) => group.groupName.toLowerCase().contains(normalized))
        .toList();
  }

  /// Filter used by group discovery: the text matches the group name (anywhere,
  /// any letter case) or equals the group's identifier exactly, and, when a
  /// [category] is chosen, only groups of that category are kept.
  static List<GroupEntity> filterForDiscovery(
    Iterable<GroupEntity> groups,
    String query, {
    String? category,
  }) {
    final trimmed = query.trim();
    final lower = trimmed.toLowerCase();
    return groups.where((group) {
      if (category != null && GroupCategories.normalize(group.category) != category) {
        return false;
      }
      if (lower.isEmpty) return true;
      return group.groupName.toLowerCase().contains(lower) || group.groupId == trimmed;
    }).toList();
  }
}
