/// Shared client-side role checks for group UI. Firestore rules remain the
/// authoritative security boundary; these helpers only control visible actions.
class GroupPermissions {
  static bool isModeratorRole(String role) =>
      role == 'owner' || role == 'moderator';

  static bool canManageDetails({
    required bool isOwner,
    required String memberRole,
  }) =>
      isOwner || memberRole == 'moderator';

  static bool canChangeRole({
    required String actorRole,
    required String targetRole,
    required bool isSelf,
  }) =>
      actorRole == 'owner' &&
      !isSelf &&
      targetRole != 'owner' &&
      (targetRole == 'member' || targetRole == 'moderator');

  static bool canRemoveMember({
    required String actorRole,
    required String targetRole,
    required bool isSelf,
  }) =>
      !isSelf &&
      targetRole != 'owner' &&
      (actorRole == 'owner' ||
          (actorRole == 'moderator' && targetRole == 'member'));
}
