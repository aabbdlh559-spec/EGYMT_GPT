import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/auth/auth_error_messages.dart';

void main() {
  group('linking a guest account', () {
    test('a duplicate email or Google account is reported as belonging to another account', () {
      expect(AuthErrors.fromLinkCode('email-already-in-use'), AuthErrorKind.linkEmailInUse);
      expect(AuthErrors.fromLinkCode('credential-already-in-use'), AuthErrorKind.linkEmailInUse);
    });

    test('weak password, invalid email and network are recognised', () {
      expect(AuthErrors.fromLinkCode('weak-password'), AuthErrorKind.weakPassword);
      expect(AuthErrors.fromLinkCode('invalid-email'), AuthErrorKind.invalidEmail);
      expect(AuthErrors.fromLinkCode('network-request-failed'), AuthErrorKind.network);
    });

    test('Google specific codes', () {
      expect(AuthErrors.fromLinkCode('google-cancelled'), AuthErrorKind.googleCancelled);
      expect(AuthErrors.fromLinkCode('google-not-configured'), AuthErrorKind.googleNotConfigured);
      expect(AuthErrors.fromLinkCode('provider-already-linked'), AuthErrorKind.providerAlreadyLinked);
    });

    test('unknown codes fall back to the generic kind', () {
      expect(AuthErrors.fromLinkCode('some-unknown-code'), AuthErrorKind.unknown);
    });
  });

  group('sign-in and registration', () {
    test('wrong credentials share one kind so the app does not reveal which accounts exist', () {
      expect(AuthErrors.fromSignInCode('user-not-found'), AuthErrorKind.wrongCredentials);
      expect(AuthErrors.fromSignInCode('wrong-password'), AuthErrorKind.wrongCredentials);
      expect(AuthErrors.fromSignInCode('invalid-credential'), AuthErrorKind.wrongCredentials);
    });

    test('registration with a used email', () {
      expect(AuthErrors.fromSignInCode('email-already-in-use'), AuthErrorKind.emailInUse);
    });

    test('rate limits, disabled accounts and unknown codes', () {
      expect(AuthErrors.fromSignInCode('too-many-requests'), AuthErrorKind.tooManyRequests);
      expect(AuthErrors.fromSignInCode('user-disabled'), AuthErrorKind.userDisabled);
      expect(AuthErrors.fromSignInCode('nope'), AuthErrorKind.unknown);
    });
  });
}
