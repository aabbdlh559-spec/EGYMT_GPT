import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/domain/entities/single_chat_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/create_group_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/single_chat_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';
import 'package:self_host_group_chat_app/page_const.dart';

class OnGenerateRoute {
  static Route<dynamic> route(RouteSettings settings) {
    final args = settings.arguments;

    switch (settings.name) {
      case PageConst.createGroupPage:
        if (args is String) {
          return materialBuilder(widget: CreateGroupPage(uid: args));
        }
        return materialBuilder(widget: ErrorPage());
      case PageConst.singleChatPage:
        if (args is SingleChatEntity) {
          return materialBuilder(widget: SingleChatPage(singleChatEntity: args));
        }
        return materialBuilder(widget: ErrorPage());
      default:
        return materialBuilder(widget: ErrorPage());
    }
  }
}

/// Shown when a route has no page or is opened with the wrong arguments.
class ErrorPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.errorPageTitle)),
      body: EgymtEmptyState(icon: Icons.error_outline, message: l10n.errorPageBody),
    );
  }
}

MaterialPageRoute materialBuilder({required Widget widget}) {
  return MaterialPageRoute(builder: (_) => widget);
}
