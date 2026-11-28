/// Features that only work with rules found in `firestore.rules.proposed`.
///
/// The published `firestore.rules` has no `directChats` and no `presence` match, so
/// every read and write to them is denied by the final `{document=**}` rule. While a
/// flag is false the feature is hidden or inert, so the app never looks as if it works
/// when it cannot.
///
/// To enable one: review and test the proposed rules, publish them (needs the project
/// owner's approval), then set the flag to true and release a new build.
class ProposedRulesFeatures {
  /// Private one-to-one chats (`directChats/{chatId}`).
  static const bool directChat = false;

  /// Online / last-seen status (`presence/{uid}/sessions/{sessionId}`).
  static const bool presence = false;
}
