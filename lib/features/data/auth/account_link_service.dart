import 'package:firebase_auth/firebase_auth.dart';

/// Links the current anonymous (guest) account to a permanent credential.
///
/// Uses User.linkWithCredential, so the UID stays the same and the profile,
/// chats and groups that belong to that UID remain attached. It never creates a
/// second account, never merges accounts and never moves data between UIDs.
class AccountLinkService {
  final FirebaseAuth _auth;

  AccountLinkService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  /// True when the current session is a guest (anonymous) account.
  bool get isGuest => _auth.currentUser?.isAnonymous ?? false;

  /// Links the current account to an email and password.
  ///
  /// Throws FirebaseAuthException. Common codes:
  /// - email-already-in-use / credential-already-in-use: the email belongs to
  ///   another account. Nothing is linked and nothing is merged.
  /// - provider-already-linked: this account already has a permanent credential.
  Future<User> linkWithEmail({
    required String email,
    required String password,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'no-current-user',
        message: 'No active session.',
      );
    }
    final credential = EmailAuthProvider.credential(
      email: email.trim(),
      password: password,
    );
    final result = await user.linkWithCredential(credential);
    return result.user ?? user;
  }
}
