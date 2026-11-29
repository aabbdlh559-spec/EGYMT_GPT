import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

/// Id of the friendship document between two users: both uids, sorted, joined
/// with `_`. Both users compute the same id, so there is one record per pair.
String friendshipId(String a, String b) {
  final sorted = <String>[a, b]..sort();
  return '${sorted[0]}_${sorted[1]}';
}

/// Id of a friend request document.
String friendRequestId(String fromUid, String toUid) => '${fromUid}_$toUid';

enum FriendRelation { self, friend, requestSent, requestReceived, none }

/// How the current user relates to other users.
class FriendRelations {
  final String myUid;
  final Set<String> friendUids;
  final Set<String> sentTo;
  final Set<String> receivedFrom;

  const FriendRelations({
    required this.myUid,
    this.friendUids = const <String>{},
    this.sentTo = const <String>{},
    this.receivedFrom = const <String>{},
  });

  FriendRelation of(String otherUid) {
    if (otherUid == myUid) return FriendRelation.self;
    if (friendUids.contains(otherUid)) return FriendRelation.friend;
    if (receivedFrom.contains(otherUid)) return FriendRelation.requestReceived;
    if (sentTo.contains(otherUid)) return FriendRelation.requestSent;
    return FriendRelation.none;
  }
}

class FriendLists {
  FriendLists._();

  /// "My friends": only users with an accepted friendship, never the user
  /// themselves, no duplicates, sorted by name.
  static List<UserEntity> friendsOnly({
    required Iterable<UserEntity> users,
    required Set<String> friendUids,
    required String myUid,
  }) {
    final byUid = <String, UserEntity>{};
    for (final user in users) {
      if (user.uid.isEmpty || user.uid == myUid) continue;
      if (!friendUids.contains(user.uid)) continue;
      byUid[user.uid] = user;
    }
    return _sortByName(byUid.values);
  }

  /// Search results for "find friends": never the user themselves, no duplicates.
  static List<UserEntity> searchResults({
    required Iterable<UserEntity> candidates,
    required String myUid,
  }) {
    final byUid = <String, UserEntity>{};
    for (final user in candidates) {
      if (user.uid.isEmpty || user.uid == myUid) continue;
      byUid[user.uid] = user;
    }
    return _sortByName(byUid.values);
  }

  static List<UserEntity> _sortByName(Iterable<UserEntity> users) {
    final result = users.toList();
    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  /// Filters an already-loaded list (the friends the user has) by name or ID.
  static List<UserEntity> filter(Iterable<UserEntity> users, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return users.toList();
    return users
        .where((user) =>
            user.name.toLowerCase().contains(q) || user.publicId.contains(q))
        .toList();
  }
}

/// What the user typed in the "find friends" box.
class UserSearchQuery {
  final String normalizedName;
  final String? publicId;

  const UserSearchQuery._(this.normalizedName, this.publicId);

  bool get isEmpty => normalizedName.isEmpty && publicId == null;

  /// An exact eight-digit user ID. Those are looked up by ID, as before.
  bool get isIdLookup => publicId != null;

  factory UserSearchQuery.parse(String input) {
    final text = _asciiDigits(input.trim());
    // Accept an ID pasted with common visual separators, while not treating
    // arbitrary names containing digits as an ID lookup.
    final idCandidate = text.replaceAll(RegExp(r'[\\s#-]'), '');
    if (RegExp(r'^[0-9]{8}
  /// Converts Arabic-Indic and extended Arabic-Indic digits to 0-9, so an ID typed
  /// on an Arabic keyboard still matches. Uses code points, not Arabic literals.
  static String _asciiDigits(String value) {
    final buffer = StringBuffer();
    for (final unit in value.runes) {
      if (unit >= 0x0660 && unit <= 0x0669) {
        buffer.writeCharCode(0x30 + unit - 0x0660);
      } else if (unit >= 0x06F0 && unit <= 0x06F9) {
        buffer.writeCharCode(0x30 + unit - 0x06F0);
      } else {
        buffer.writeCharCode(unit);
      }
    }
    return buffer.toString();
  }
}

/// The public directory entry of a user (`userDirectory/{uid}`): the only profile
/// data that name-based user discovery can see. Returns null when the user must
/// not be listed: they hid themselves, or have no name / ID yet.
class UserDirectoryEntry {
  UserDirectoryEntry._();

  /// Changes whenever the published entry would change (or stop existing), so the
  /// app writes the directory only when it has to.
  static String signature(UserEntity user) {
    final entry = forUser(user);
    if (entry == null) return 'none';
    return '${entry['name']}|${entry['publicId']}|${entry['profileUrl']}';
  }

  static Map<String, dynamic>? forUser(UserEntity user) {
    final name = user.name.trim();
    if (user.uid.isEmpty || !user.discoverable) return null;
    if (name.isEmpty || user.publicId.length != 8) return null;
    return <String, dynamic>{
      'uid': user.uid,
      'name': name.length > 80 ? name.substring(0, 80) : name,
      'nameLower': (name.length > 80 ? name.substring(0, 80) : name).toLowerCase(),
      'publicId': user.publicId,
      'profileUrl': user.profileUrl,
    };
  }
}
).hasMatch(idCandidate)
        && RegExp(r'^[0-9\\s#-]+
  /// Converts Arabic-Indic and extended Arabic-Indic digits to 0-9, so an ID typed
  /// on an Arabic keyboard still matches. Uses code points, not Arabic literals.
  static String _asciiDigits(String value) {
    final buffer = StringBuffer();
    for (final unit in value.runes) {
      if (unit >= 0x0660 && unit <= 0x0669) {
        buffer.writeCharCode(0x30 + unit - 0x0660);
      } else if (unit >= 0x06F0 && unit <= 0x06F9) {
        buffer.writeCharCode(0x30 + unit - 0x06F0);
      } else {
        buffer.writeCharCode(unit);
      }
    }
    return buffer.toString();
  }
}

/// The public directory entry of a user (`userDirectory/{uid}`): the only profile
/// data that name-based user discovery can see. Returns null when the user must
/// not be listed: they hid themselves, or have no name / ID yet.
class UserDirectoryEntry {
  UserDirectoryEntry._();

  /// Changes whenever the published entry would change (or stop existing), so the
  /// app writes the directory only when it has to.
  static String signature(UserEntity user) {
    final entry = forUser(user);
    if (entry == null) return 'none';
    return '${entry['name']}|${entry['publicId']}|${entry['profileUrl']}';
  }

  static Map<String, dynamic>? forUser(UserEntity user) {
    final name = user.name.trim();
    if (user.uid.isEmpty || !user.discoverable) return null;
    if (name.isEmpty || user.publicId.length != 8) return null;
    return <String, dynamic>{
      'uid': user.uid,
      'name': name.length > 80 ? name.substring(0, 80) : name,
      'nameLower': (name.length > 80 ? name.substring(0, 80) : name).toLowerCase(),
      'publicId': user.publicId,
      'profileUrl': user.profileUrl,
    };
  }
}
).hasMatch(text)) {
      return UserSearchQuery._(idCandidate, idCandidate);
    }
    return UserSearchQuery._(text.toLowerCase(), null);
  }

  /// Converts Arabic-Indic and extended Arabic-Indic digits to 0-9, so an ID typed
  /// on an Arabic keyboard still matches. Uses code points, not Arabic literals.
  static String _asciiDigits(String value) {
    final buffer = StringBuffer();
    for (final unit in value.runes) {
      if (unit >= 0x0660 && unit <= 0x0669) {
        buffer.writeCharCode(0x30 + unit - 0x0660);
      } else if (unit >= 0x06F0 && unit <= 0x06F9) {
        buffer.writeCharCode(0x30 + unit - 0x06F0);
      } else {
        buffer.writeCharCode(unit);
      }
    }
    return buffer.toString();
  }
}

/// The public directory entry of a user (`userDirectory/{uid}`): the only profile
/// data that name-based user discovery can see. Returns null when the user must
/// not be listed: they hid themselves, or have no name / ID yet.
class UserDirectoryEntry {
  UserDirectoryEntry._();

  /// Changes whenever the published entry would change (or stop existing), so the
  /// app writes the directory only when it has to.
  static String signature(UserEntity user) {
    final entry = forUser(user);
    if (entry == null) return 'none';
    return '${entry['name']}|${entry['publicId']}|${entry['profileUrl']}';
  }

  static Map<String, dynamic>? forUser(UserEntity user) {
    final name = user.name.trim();
    if (user.uid.isEmpty || !user.discoverable) return null;
    if (name.isEmpty || user.publicId.length != 8) return null;
    return <String, dynamic>{
      'uid': user.uid,
      'name': name.length > 80 ? name.substring(0, 80) : name,
      'nameLower': (name.length > 80 ? name.substring(0, 80) : name).toLowerCase(),
      'publicId': user.publicId,
      'profileUrl': user.profileUrl,
    };
  }
}
