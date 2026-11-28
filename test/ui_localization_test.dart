import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/auth/auth_error_messages.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/direct_chat_errors.dart';
import 'package:self_host_group_chat_app/features/data/locale/language_store.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_logic.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/language_switch.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

Widget _app(Locale locale, Widget child) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

/// Captures what a widget sees in its BuildContext.
class _Probe extends StatelessWidget {
  final void Function(BuildContext context) onBuild;

  const _Probe(this.onBuild);

  @override
  Widget build(BuildContext context) {
    onBuild(context);
    return SizedBox.shrink();
  }
}

void main() {
  testWidgets('Arabic is right-to-left and English is left-to-right', (tester) async {
    TextDirection? direction;
    await tester.pumpWidget(_app(Locale('ar'), _Probe((c) => direction = Directionality.of(c))));
    expect(direction, TextDirection.rtl);

    await tester.pumpWidget(_app(Locale('en'), _Probe((c) => direction = Directionality.of(c))));
    await tester.pumpAndSettle();
    expect(direction, TextDirection.ltr);
  });

  testWidgets('every direct-chat error has text in both languages', (tester) async {
    for (final locale in [Locale('en'), Locale('ar')]) {
      late AppLocalizations l10n;
      await tester.pumpWidget(_app(locale, _Probe((c) => l10n = AppLocalizations.of(c)!)));
      await tester.pumpAndSettle();
      for (final error in DirectChatError.values) {
        expect(directChatErrorText(l10n, error).trim(), isNotEmpty, reason: '$error ${locale.languageCode}');
      }
    }
  });

  testWidgets('every auth error has text in both languages', (tester) async {
    late AppLocalizations en;
    late AppLocalizations ar;
    await tester.pumpWidget(_app(Locale('en'), _Probe((c) => en = AppLocalizations.of(c)!)));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app(Locale('ar'), _Probe((c) => ar = AppLocalizations.of(c)!)));
    await tester.pumpAndSettle();
    for (final kind in AuthErrorKind.values) {
      final english = authErrorText(en, kind);
      final arabic = authErrorText(ar, kind);
      expect(english.trim(), isNotEmpty);
      expect(arabic.trim(), isNotEmpty);
      expect(arabic, isNot(english), reason: '$kind is not translated');
    }
  });

  testWidgets('the member count uses the Arabic plural forms', (tester) async {
    late AppLocalizations ar;
    await tester.pumpWidget(_app(Locale('ar'), _Probe((c) => ar = AppLocalizations.of(c)!)));
    await tester.pumpAndSettle();
    expect(ar.gmMembersTitle(1), 'عضو واحد');
    expect(ar.gmMembersTitle(2), 'عضوان');
    expect(ar.gmMembersTitle(5), '5 أعضاء');
    expect(ar.gmMembersTitle(11), '11 عضواً');
  });

  testWidgets('presence text is localized', (tester) async {
    String? online;
    String? offline;
    await tester.pumpWidget(_app(Locale('ar'), _Probe((c) {
      online = presenceText(c, const PresenceStatus(PresenceKind.online));
      offline = presenceText(c, const PresenceStatus(PresenceKind.offline));
    })));
    await tester.pumpAndSettle();
    expect(online, 'متصل الآن');
    expect(offline, 'غير متصل');

    String? today;
    await tester.pumpWidget(_app(Locale('en'), _Probe((c) {
      today = presenceText(c, PresenceStatus(PresenceKind.lastSeenToday, DateTime(2026, 11, 23, 9, 5)));
    })));
    await tester.pumpAndSettle();
    expect(today, startsWith('Last seen today at'));
  });

  testWidgets('the language switch changes the language and saves it', (tester) async {
    final device = InMemoryLanguageStore();
    final cubit = LocaleCubit(
      deviceStore: device,
      accountStore: InMemoryAccountLanguageStore(),
      deviceLocale: () => Locale('en'),
    );

    await tester.pumpWidget(
      BlocProvider<LocaleCubit>.value(
        value: cubit,
        child: BlocBuilder<LocaleCubit, Locale>(
          builder: (context, locale) => MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: LanguageSwitch(onSelected: (code) => cubit.setDeviceLanguage(code)),
            ),
          ),
        ),
      ),
    );
    expect(cubit.state.languageCode, 'en');

    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();

    expect(cubit.state.languageCode, 'ar');
    expect(device.value, 'ar');
    await cubit.close();
  });

  testWidgets('EgymtButton fires its callback, and ignores taps when busy or disabled', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(Locale('en'), EgymtButton(label: 'Go', onTap: () => taps++)));
    await tester.tap(find.text('Go'));
    expect(taps, 1);

    await tester.pumpWidget(_app(Locale('en'), EgymtButton(label: 'Go', busy: true, onTap: () => taps++)));
    await tester.tap(find.byType(EgymtButton));
    expect(taps, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpWidget(_app(Locale('en'), EgymtButton(label: 'Go', onTap: null)));
    await tester.tap(find.text('Go'));
    expect(taps, 1);
  });

  testWidgets('EgymtEmptyState shows its message', (tester) async {
    await tester.pumpWidget(
      _app(Locale('ar'), EgymtEmptyState(icon: Icons.groups_outlined, message: 'لا توجد مجموعات')),
    );
    expect(find.text('لا توجد مجموعات'), findsOneWidget);
  });
}
