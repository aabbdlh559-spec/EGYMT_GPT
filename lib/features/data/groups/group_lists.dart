import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

/// Group discovery categories. The id is what is stored in Firestore; the visible
/// label comes from the localization files (see `groupCategoryLabel`).
class GroupCategories {
  static const String general = 'general';
  static const String fitness = 'fitness';
  static const String sports = 'sports';
  static const String games = 'games';
  static const String education = 'education';
  static const String social = 'social';
  static const String other = 'other';

  static const List<String> all = <String>[
    general,
    fitness,
    sports,
    games,
    education,
    social,
    other,
  ];

  /// Unknown or missing values (older groups) count as [general].
  static String normalize(String? value) =>
      value != null && all.contains(value) ? value : general;
}

/// Rules for which groups appear in which list. These are pure functions so the
/// privacy behaviour (a user sees only their own groups in the main list, and
/// public groups only in discovery) can be tested without Firebase.
class GroupLists {
  GroupLists._();

  /// "My groups": only groups the user is actually a member of, without
  /// duplicates, and without groups the user hid from their own list.
  /// Creating a group does not matter here; membership does.
  static List<GroupEntity> mine({
    required Iterable<GroupEntity> groups,
    required Set<String> memberGroupIds,
    Set<String> hiddenGroupIds = const <String>{},
  }) {
    final byId = <String, GroupEntity>{};
    for (final group in groups) {
      if (group.groupId.isEmpty) continue;
      if (!memberGroupIds.contains(group.groupId)) continue;
      if (hiddenGroupIds.contains(group.groupId)) continue;
      byId[group.groupId] = group;
    }
    return sortNewestFirst(byId.values);
  }

  /// Groups the user created and still owns. Ownership is read from the group
  /// ([GroupEntity.uid]); membership is still required, so a group the user is no
  /// longer part of never shows up.
  static List<GroupEntity> managed({
    required Iterable<GroupEntity> groups,
    required Set<String> memberGroupIds,
    required String uid,
  }) {
    final byId = <String, GroupEntity>{};
    for (final group in groups) {
      if (group.groupId.isEmpty || group.uid != uid) continue;
      if (!memberGroupIds.contains(group.groupId)) continue;
      byId[group.groupId] = group;
    }
    return sortNewestFirst(byId.values);
  }

  /// Discovery: public groups the user can ask to join. Private (invite-only)
  /// groups are never listed, and groups the user already belongs to are left
  /// out because they live in "My groups".
  static List<GroupEntity> discoverable({
    required Iterable<GroupEntity> candidates,
    required Set<String> memberGroupIds,
  }) {
    final byId = <String, GroupEntity>{};
    for (final group in candidates) {
      if (group.groupId.isEmpty) continue;
      if (group.joinMode == 'inviteOnly') continue;
      if (memberGroupIds.contains(group.groupId)) continue;
      byId[group.groupId] = group;
    }
    return sortNewestFirst(byId.values);
  }

  static List<GroupEntity> sortNewestFirst(Iterable<GroupEntity> groups) {
    final result = groups.toList();
    result.sort((a, b) {
      final aTime = a.creationTime;
      final bTime = b.creationTime;
      if (aTime == null && bTime == null) return a.groupName.compareTo(b.groupName);
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      final byTime = bTime.compareTo(aTime);
      return byTime != 0 ? byTime : a.groupName.compareTo(b.groupName);
    });
    return result;
  }
}
