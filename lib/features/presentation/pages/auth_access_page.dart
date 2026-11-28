import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/data/auth/auth_error_messages.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/auth/auth_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/language_switch.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Sign-in / registration screen for people who are signed out.
class AuthAccessPage extends StatefulWidget {
  const AuthAccessPage({Key? key}) : super(key: key);

  @override
  _AuthAccessPageState createState() => _AuthAccessPageState();
}

class _AuthAccessPageState extends State<AuthAccessPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();

  bool _register = false;
  bool _busy = false;
  bool _hidePassword = true;

  /// Built at display time so the message follows a language change.
  String Function(AppLocalizations l10n)? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  void _fail(String Function(AppLocalizations l10n) message) {
    setState(() => _error = message);
  }

  Future<void> _submit() async {
    if (_busy) return;

    final email = _email.text.trim();
    final password = _password.text;
    final name = _name.text.trim();

    if (_register && name.isEmpty) {
      _fail((l) => l.authEnterName);
      return;
    }
    if (_register && name.length > 40) {
      _fail((l) => l.authNameTooLong);
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _fail((l) => l.authEnterValidEmail);
      return;
    }
    if (password.length < 6) {
      _fail((l) => l.authPasswordTooShort);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final cubit = context.read<AuthCubit>();
      if (_register) {
        await cubit.createEmailAccount(name: name, email: email, password: password);
      } else {
        await cubit.signInWithEmail(email: email, password: password);
      }
    } on FirebaseAuthException catch (e) {
      final kind = AuthErrors.fromSignInCode(e.code);
      if (mounted) _fail((l) => authErrorText(l, kind));
    } catch (_) {
      if (mounted) _fail((l) => l.authGenericFailure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthCubit>().signInWithGoogle();
    } on FirebaseAuthException catch (e) {
      final kind = AuthErrors.fromLinkCode(e.code);
      if (mounted && kind != AuthErrorKind.googleCancelled) {
        _fail((l) => authErrorText(l, kind));
      }
    } catch (_) {
      if (mounted) _fail((l) => l.authGenericFailure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _fail((l) => l.authEnterEmailFirst);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await context.read<AuthCubit>().sendPasswordReset(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.authResetSent)),
        );
      }
    } on FirebaseAuthException catch (e) {
      final kind = AuthErrors.fromSignInCode(e.code);
      if (mounted) _fail((l) => authErrorText(l, kind));
    } catch (_) {
      if (mounted) _fail((l) => l.authResetFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final googleOn = context.read<AuthCubit>().googleGateway.isConfigured;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: LanguageSwitch(
                      onSelected: (code) =>
                          context.read<LocaleCubit>().setDeviceLanguage(code),
                    ),
                  ),
                  SizedBox(height: 12),
                  Center(child: EgymtLogo(size: 64, showWordmark: true)),
                  SizedBox(height: 32),
                  Text(
                    _register ? l10n.authCreateAccount : l10n.authSignIn,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: egText),
                  ),
                  SizedBox(height: 8),
                  Text(
                    _register ? l10n.authRegisterSubtitle : l10n.authSignInSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: egMuted, height: 1.5),
                  ),
                  SizedBox(height: 28),
                  if (_register) ...[
                    EgymtField(
                      controller: _name,
                      hint: l10n.authNameHint,
                      icon: Icons.person_outline,
                    ),
                    SizedBox(height: 12),
                  ],
                  EgymtField(
                    controller: _email,
                    hint: l10n.authEmailHint,
                    icon: Icons.mail_outline,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  SizedBox(height: 12),
                  EgymtField(
                    controller: _password,
                    hint: l10n.authPasswordHint,
                    icon: Icons.lock_outline,
                    obscure: _hidePassword,
                    suffix: IconButton(
                      icon: Icon(
                        _hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: egMuted,
                      ),
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                    ),
                  ),
                  if (_error != null) ...[
                    SizedBox(height: 12),
                    Text(
                      _error!(l10n),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: egError, height: 1.4),
                    ),
                  ],
                  SizedBox(height: 20),
                  EgymtButton(
                    label: _register ? l10n.authRegisterButton : l10n.authSignInButton,
                    busy: _busy,
                    onTap: _submit,
                  ),
                  if (!_register)
                    TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      child: Text(l10n.authForgotPassword, style: TextStyle(color: egOrange)),
                    ),
                  SizedBox(height: 4),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _register = !_register;
                              _error = null;
                            }),
                    child: Text(
                      _register ? l10n.authHaveAccount : l10n.authNoAccount,
                      style: TextStyle(color: egText),
                    ),
                  ),
                  SizedBox(height: 12),
                  if (googleOn) ...[
                    EgymtButton(
                      label: l10n.authGoogleSignIn,
                      icon: Icons.account_circle_outlined,
                      outlined: true,
                      onTap: _busy ? null : _google,
                    ),
                    SizedBox(height: 12),
                  ],
                  EgymtButton(
                    label: l10n.authContinueGuest,
                    outlined: true,
                    onTap: _busy ? null : () => context.read<AuthCubit>().continueAsGuest(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
