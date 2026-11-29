/// Features that only work with rules found in `firestore.rules.proposed`.
///
/// Feature switches for Firestore-backed capabilities. Direct chats have rules in
/// `firestore.rules`; presence still depends on the proposed rules being published.
/// Keep a capability disabled until its deployed rules have been verified.
class ProposedRulesFeatures {
  /// Private one-to-one chats (`directChats/{chatId}`).
  static const bool directChat = true;

  /// Online / last-seen status (`presence/{uid}/sessions/{sessionId}`).
  static const bool presence = false;
}
