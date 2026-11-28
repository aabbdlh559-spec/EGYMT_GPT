import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Links the current account to Google.
///
/// The code below is real: it opens the Google account picker and calls
/// `linkWithCredential`, so a guest keeps the same UID, profile, chats and groups.
/// If the Google account already belongs to another EGYMT account, Firebase refuses
/// and nothing is merged or replaced, so no data can be lost.
///
/// It only works once these are done OUTSIDE the code (they cannot be verified here):
///  1. Google provider enabled in Firebase Console -> Authentication.
///  2. SHA-1 and SHA-256 of the signing key added to the Android app, then a new
///     android/app/google-services.json downloaded (its `oauth_client` is empty today).
///
/// Until then [GoogleAuthGateway.enabled] stays false and the UI shows no Google button.
/// Turn it on per build with:
///   flutter build apk --dart-define=GOOGLE_SIGNIN_ENABLED=true
abstract class GoogleAuthGateway {
  bool get isConfigured;

  /// Links the signed-in account to Google. Throws [FirebaseAuthException];
  /// the code 'google-cancelled' means the user closed the picker.
  Future<void> linkCurrentAccount();

  /// Signs in (or creates an account) with Google. Used from the access screen,
  /// when nobody is signed in, so no guest data can be replaced.
  Future<User> signIn();
}

class GoogleAuthGatewayFactory {
  /// Build flag. False by default so nothing fake is ever shown.
  static const bool enabled =
      bool.fromEnvironment('GOOGLE_SIGNIN_ENABLED', defaultValue: false);

  static GoogleAuthGateway create() =>
      enabled ? FirebaseGoogleAuthGateway() : const UnconfiguredGoogleAuthGateway();
}

class UnconfiguredGoogleAuthGateway implements GoogleAuthGateway {
  const UnconfiguredGoogleAuthGateway();

  @override
  bool get isConfigured => false;

  @override
  Future<void> linkCurrentAccount() async {
    throw FirebaseAuthException(
      code: 'google-not-configured',
      message: 'Google sign-in is not enabled in this build.',
    );
  }

  @override
  Future<User> signIn() async {
    throw FirebaseAuthException(
      code: 'google-not-configured',
      message: 'Google sign-in is not enabled in this build.',
    );
  }
}

class FirebaseGoogleAuthGateway implements GoogleAuthGateway {
  final FirebaseAuth _auth;
  final GoogleSignIn _google;

  FirebaseGoogleAuthGateway({FirebaseAuth? auth, GoogleSignIn? google})
      : _auth = auth ?? FirebaseAuth.instance,
        _google = google ?? GoogleSignIn();

  @override
  bool get isConfigured => true;

  Future<AuthCredential> _pickCredential() async {
    final account = await _google.signIn();
    if (account == null) {
      throw FirebaseAuthException(code: 'google-cancelled', message: 'Cancelled.');
    }
    final tokens = await account.authentication;
    return GoogleAuthProvider.credential(
      accessToken: tokens.accessToken,
      idToken: tokens.idToken,
    );
  }

  @override
  Future<User> signIn() async {
    final credential = await _pickCredential();
    final result = await _auth.signInWithCredential(credential);
    final user = result.user;
    if (user == null) {
      throw FirebaseAuthException(code: 'no-current-user', message: 'No user returned.');
    }
    return user;
  }

  @override
  Future<void> linkCurrentAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(code: 'no-current-user', message: 'No active session.');
    }
    final credential = await _pickCredential();
    try {
      await user.linkWithCredential(credential);
    } on FirebaseAuthException {
      // Do not keep a Google session that was not linked to the account.
      await _google.signOut();
      rethrow;
    }
  }
}
