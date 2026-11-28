import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/auth/auth_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/auth_access_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/home_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';

/// Restores the saved Firebase session before selecting the app or access screen.
class StartupGate extends StatelessWidget {
  const StartupGate({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, authState) {
        if (authState is Authenticated) return HomePage(uid: authState.uid);
        if (authState is AuthSignedOut) return const AuthAccessPage();
        if (authState is UnAuthenticated) {
          return _StartupError(
            reason: authState.reason,
            onRetry: () => context.read<AuthCubit>().appStarted(),
          );
        }
        return _Splash();
      },
    );
  }
}

class _Splash extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EgymtLogo(size: 64, showWordmark: true),
            SizedBox(height: 28),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(egOrange),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartupError extends StatelessWidget {
  final VoidCallback onRetry;
  final String reason;
  const _StartupError({required this.onRetry, required this.reason});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off, size: 48, color: egMuted),
                SizedBox(height: 18),
                Text(AppLocalizations.of(context)!.startupCouldNotConnect,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: egText)),
                SizedBox(height: 8),
                Text('${AppLocalizations.of(context)!.startupCheckConnection}\n\n${AppLocalizations.of(context)!.errorLabel}: $reason',
                  textAlign: TextAlign.center, style: TextStyle(color: egMuted, height: 1.5)),
                SizedBox(height: 28),
                EgymtButton(label: AppLocalizations.of(context)!.tryAgain, onTap: onRetry),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
