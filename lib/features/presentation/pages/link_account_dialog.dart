import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/data/auth/auth_error_messages.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/auth/auth_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Collects an email and password and links them to the current guest account.
/// Returns true when linking succeeds. Nothing is merged or moved automatically.
class LinkAccountDialog extends StatefulWidget {
  const LinkAccountDialog({Key? key}) : super(key: key);

  @override
  _LinkAccountDialogState createState() => _LinkAccountDialogState();
}

class _LinkAccountDialogState extends State<LinkAccountDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  String Function(AppLocalizations l10n)? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = (l) => l.linkEnterBoth);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await BlocProvider.of<AuthCubit>(context).linkWithEmail(email: email, password: password);
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseAuthException catch (error) {
      final kind = AuthErrors.fromLinkCode(error.code);
      if (mounted) setState(() => _error = (l) => authErrorText(l, kind));
    } catch (_) {
      if (mounted) setState(() => _error = (l) => authErrorText(l, AuthErrorKind.unknown));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: egCharcoal,
      title: Text(l10n.linkAccountTitle, style: TextStyle(color: egText)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.linkAccountBody, style: TextStyle(color: egMuted, height: 1.5)),
            SizedBox(height: 16),
            EgymtField(
              controller: _emailController,
              hint: l10n.authEmailHint,
              icon: Icons.mail_outline,
              keyboardType: TextInputType.emailAddress,
            ),
            SizedBox(height: 12),
            EgymtField(
              controller: _passwordController,
              hint: l10n.linkPasswordHint,
              icon: Icons.lock_outline,
              obscure: true,
            ),
            if (_error != null) ...[
              SizedBox(height: 12),
              Text(_error!(l10n), style: TextStyle(color: egError, height: 1.4)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel, style: TextStyle(color: egMuted)),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: egOrange),
                )
              : Text(l10n.linkButton, style: TextStyle(color: egOrange)),
        ),
      ],
    );
  }
}
