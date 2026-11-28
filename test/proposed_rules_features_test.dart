import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/rules/proposed_rules_features.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/single_item_user_widget.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';

Widget _app(Widget child) {
  return MaterialApp(
    locale: Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  test('features that need unpublished rules stay off until the rules are published', () {
    // Flip these only after firestore.rules.proposed is reviewed, tested and published.
    expect(ProposedRulesFeatures.directChat, isFalse);
    expect(ProposedRulesFeatures.presence, isFalse);
  });

  testWidgets('the user tile shows no online / last-seen line when presence is off', (tester) async {
    final user = UserEntity(uid: 'u1', name: 'Sara', status: '');

    await tester.pumpWidget(_app(SingleItemStoriesStatusWidget(user: user, showPresence: false)));
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Offline'), findsNothing);

    await tester.pumpWidget(_app(SingleItemStoriesStatusWidget(user: user, showPresence: true)));
    expect(find.text('Offline'), findsOneWidget);
  });
}
