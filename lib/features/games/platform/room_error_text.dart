import 'package:self_host_group_chat_app/l10n/app_localizations.dart';

import 'room_repository.dart';

String roomErrorText(AppLocalizations l10n, RoomError error) {
  switch (error) {
    case RoomError.notFound:
      return l10n.gameErrNotFound;
    case RoomError.full:
      return l10n.gameErrFull;
    case RoomError.alreadyStarted:
      return l10n.gameErrStarted;
    case RoomError.expired:
      return l10n.gameErrExpired;
    case RoomError.notAllowed:
      return l10n.gameErrNotAllowed;
    case RoomError.invalidCode:
      return l10n.gameErrInvalidCode;
    case RoomError.failed:
      return l10n.gameErrFailed;
  }
}
