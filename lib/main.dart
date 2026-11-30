import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:self_host_group_chat_app/app_const.dart';
import 'package:self_host_group_chat_app/features/data/notifications/egymt_notification_service.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/auth/auth_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/chat/chat_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/group/group_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/theme/egymt_theme_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/user/user_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/startup_gate.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/injection_container.dart' as di;
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'on_generate_route.dart';

@pragma('vm:entry-point')
Future<void> egymtFirebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(egymtFirebaseMessagingBackgroundHandler);
  await EgymtNotificationService.initializeLocalNotifications();
  // Keep Firestore's local disk cache enabled so previously fetched data can
  // be read while offline and pending writes can sync after reconnection.
  FirebaseFirestore.instance.settings = Settings(persistenceEnabled: true);
  await di.init();
  // Read the language saved on this device before the first frame, so the app never
  // flashes the wrong language or direction after a restart or a sign-out.
  final localeCubit = LocaleCubit();
  await localeCubit.restore();
  final themeCubit = EgymtThemeCubit();
  await themeCubit.restore();
  runApp(MyApp(localeCubit: localeCubit, themeCubit: themeCubit));
}

class MyApp extends StatelessWidget {
  final LocaleCubit localeCubit;
  final EgymtThemeCubit themeCubit;

  const MyApp({Key? key, required this.localeCubit, required this.themeCubit}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // User and group streams are started by HomePage after sign-in,
    // so no Firestore read runs before the anonymous session exists.
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>(
          create: (_) => di.sl<AuthCubit>()..appStarted(),
        ),
        BlocProvider<UserCubit>(
          create: (_) => di.sl<UserCubit>(),
        ),
        BlocProvider<GroupCubit>(
          create: (_) => di.sl<GroupCubit>(),
        ),
        BlocProvider<ChatCubit>(
          create: (_) => di.sl<ChatCubit>(),
        ),
        BlocProvider<LocaleCubit>.value(value: localeCubit),
        BlocProvider<EgymtThemeCubit>.value(value: themeCubit),
      ],
      // Rebuilds the whole app when the language changes. Directionality (RTL/LTR)
      // follows the locale automatically, so no manual direction wrapper is needed.
      child: BlocBuilder<EgymtThemeCubit, EgymtThemeChoice>(
        builder: (context, themeChoice) => BlocBuilder<LocaleCubit, Locale>(
        builder: (context, locale) => MaterialApp(
          title: AppConst.appName,
          navigatorKey: EgymtNotificationService.navigatorKey,
          onGenerateTitle: (context) => AppLocalizations.of(context)!.appName,
          debugShowCheckedModeBanner: false,
          theme: buildEgymtTheme(),
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: StartupGate(),
          onGenerateRoute: OnGenerateRoute.route,
        ),
        ),
      ),
    );
  }
}
