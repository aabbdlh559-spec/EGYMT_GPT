const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

initializeApp();
const db = getFirestore();

/**
 * Delete a group and all its Firestore descendants through the Admin SDK.
 * Only the group owner may request deletion. Re-running after a partial
 * failure is safe because recursiveDelete and the remaining deletes are
 * idempotent.
 *
 * Deploy separately after enabling Cloud Functions billing and reviewing:
 * firebase deploy --only functions:deleteGroup
 */
exports.deleteGroup = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in to delete a group.");
  }

  const groupId = request.data && request.data.groupId;
  if (typeof groupId !== "string" || !groupId.trim() || groupId.length > 256) {
    throw new HttpsError("invalid-argument", "A valid groupId is required.");
  }

  const groupRef = db.collection("groups").doc(groupId);
  const groupSnapshot = await groupRef.get();

  // Safe retry after a previous invocation completed the deletion.
  if (!groupSnapshot.exists) {
    return { deleted: true, groupId };
  }

  if (groupSnapshot.get("uid") !== request.auth.uid) {
    throw new HttpsError("permission-denied", "Only the group owner can delete it.");
  }

  // Recursively removes members, messages, join requests, activity, and any
  // future subcollections under this group channel.
  const channelRef = db.collection("groupChatChannel").doc(groupId);
  await db.recursiveDelete(channelRef);

  // Remove invite documents associated with this group in bounded batches.
  const invites = await db.collection("groupInvites")
      .where("groupId", "==", groupId).get();
  for (let offset = 0; offset < invites.docs.length; offset += 400) {
    const batch = db.batch();
    invites.docs.slice(offset, offset + 400).forEach((doc) => batch.delete(doc.ref));
    await batch.commit();
  }

  // Remove per-user hidden-group references so the UI doesn't retain stale entries.
  const hidden = await db.collectionGroup("hiddenGroups")
      .where("groupId", "==", groupId).get();
  for (let offset = 0; offset < hidden.docs.length; offset += 400) {
    const batch = db.batch();
    hidden.docs.slice(offset, offset + 400).forEach((doc) => batch.delete(doc.ref));
    await batch.commit();
  }

  // Delete the parent only after its descendants and related records are removed.
  await groupRef.delete();
  return { deleted: true, groupId };
});

/**
 * Hand a group to another member, optionally leaving it afterwards.
 * Only the current owner may call it and the new owner must already be a member,
 * so a group always has exactly one owner and never becomes ownerless. Everything
 * happens in one transaction; calling it again after success is rejected because
 * the caller is no longer the owner.
 *
 * firebase deploy --only functions:transferOwnership
 */
exports.transferOwnership = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in to transfer a group.");
  }
  const callerUid = request.auth.uid;
  const data = request.data || {};
  const groupId = data.groupId;
  const newOwnerUid = data.newOwnerUid;
  const leave = data.leave === true;

  const validId = (v) => typeof v === "string" && v.trim() && v.length <= 256;
  if (!validId(groupId) || !validId(newOwnerUid)) {
    throw new HttpsError("invalid-argument", "groupId and newOwnerUid are required.");
  }
  if (newOwnerUid === callerUid) {
    throw new HttpsError("invalid-argument", "Choose a different member as the new owner.");
  }

  const groupRef = db.collection("groups").doc(groupId);
  const membersRef = db.collection("groupChatChannel").doc(groupId).collection("members");
  const oldOwnerRef = membersRef.doc(callerUid);
  const newOwnerRef = membersRef.doc(newOwnerUid);

  await db.runTransaction(async (tx) => {
    const [group, newMember, oldMember] = await Promise.all([
      tx.get(groupRef), tx.get(newOwnerRef), tx.get(oldOwnerRef),
    ]);
    if (!group.exists) {
      throw new HttpsError("not-found", "The group does not exist.");
    }
    if (group.get("uid") !== callerUid) {
      throw new HttpsError("permission-denied", "Only the group owner can transfer it.");
    }
    if (!newMember.exists) {
      throw new HttpsError("failed-precondition", "The new owner must be a member of the group.");
    }

    tx.update(groupRef, { uid: newOwnerUid });
    tx.update(newOwnerRef, { role: "owner" });
    if (leave) {
      if (oldMember.exists) tx.delete(oldOwnerRef);
    } else if (oldMember.exists) {
      tx.update(oldOwnerRef, { role: "member" });
    }
  });

  return { transferred: true, groupId, newOwnerUid, left: leave };
});
