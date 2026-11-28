/// Auth failures as language-neutral kinds. The UI turns each kind into text with
/// AppLocalizations (see lib/l10n/l10n_texts.dart), so no message is hard-coded here
/// and the file stays free of Firebase types for unit tests.
enum AuthErrorKind {
  invalidEmail,
  wrongCredentials,
  emailInUse,
  linkEmailInUse,
  weakPassword,
  userDisabled,
  operationNotAllowed,
  tooManyRequests,
  network,
  noCurrentUser,
  providerAlreadyLinked,
  googleCancelled,
  googleNotConfigured,
  unknown,
}

class AuthErrors {
  /// Codes from sign-in, registration and password reset.
  static AuthErrorKind fromSignInCode(String code) {
    switch (code) {
      case 'invalid-email':
        return AuthErrorKind.invalidEmail;
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return AuthErrorKind.wrongCredentials;
      case 'email-already-in-use':
        return AuthErrorKind.emailInUse;
      case 'weak-password':
        return AuthErrorKind.weakPassword;
      case 'user-disabled':
        return AuthErrorKind.userDisabled;
      case 'operation-not-allowed':
        return AuthErrorKind.operationNotAllowed;
      case 'too-many-requests':
        return AuthErrorKind.tooManyRequests;
      case 'network-request-failed':
        return AuthErrorKind.network;
      default:
        return AuthErrorKind.unknown;
    }
  }

  /// Codes from linking a guest account to an email or to Google.
  /// A credential that belongs to another account is never merged.
  static AuthErrorKind fromLinkCode(String code) {
    switch (code) {
      case 'email-already-in-use':
      case 'credential-already-in-use':
        return AuthErrorKind.linkEmailInUse;
      case 'invalid-email':
        return AuthErrorKind.invalidEmail;
      case 'weak-password':
        return AuthErrorKind.weakPassword;
      case 'provider-already-linked':
        return AuthErrorKind.providerAlreadyLinked;
      case 'operation-not-allowed':
        return AuthErrorKind.operationNotAllowed;
      case 'network-request-failed':
        return AuthErrorKind.network;
      case 'no-current-user':
        return AuthErrorKind.noCurrentUser;
      case 'google-cancelled':
        return AuthErrorKind.googleCancelled;
      case 'google-not-configured':
        return AuthErrorKind.googleNotConfigured;
      default:
        return AuthErrorKind.unknown;
    }
  }
}
