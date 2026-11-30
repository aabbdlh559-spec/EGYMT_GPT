/// Reasons a private-chat action can fail. Language-neutral: the UI maps each value
/// to localized text (lib/l10n/l10n_texts.dart).
enum DirectChatError {
  notReady,
  cannotResend,
  sendFailed,
  blocked,
  editOwnOnly,
  emptyMessage,
  editFailed,
  deleteOwnOnly,
  deleteFailed,
  pinFailed,
  nothingToForward,
  forwardToSelf,
  forwardFailed,
  loadFailed,
  openFailed,
}
