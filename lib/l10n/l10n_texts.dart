import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:self_host_group_chat_app/features/data/auth/auth_error_messages.dart';
import 'package:self_host_group_chat_app/features/data/direct_chat/direct_chat_errors.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/data/presence/presence_logic.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';
import 'package:self_host_group_chat_app/l10n/app_localizations.dart';

/// `context.l10n.someKey` instead of `AppLocalizations.of(context)!.someKey`.
extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;
}

/// Clock time such as "10:32 AM" / "١٠:٣٢ ص", in the app language.
String formatClock(BuildContext context, DateTime time) {
  final locale = Localizations.localeOf(context).toString();
  return DateFormat.jm(locale).format(time);
}

String formatDate(BuildContext context, DateTime time) {
  final locale = Localizations.localeOf(context).toString();
  return DateFormat.yMMMd(locale).format(time);
}

String authErrorText(AppLocalizations l10n, AuthErrorKind kind) {
  switch (kind) {
    case AuthErrorKind.invalidEmail:
      return l10n.errInvalidEmail;
    case AuthErrorKind.wrongCredentials:
      return l10n.errWrongCredentials;
    case AuthErrorKind.emailInUse:
      return l10n.errEmailInUse;
    case AuthErrorKind.linkEmailInUse:
      return l10n.errLinkEmailInUse;
    case AuthErrorKind.weakPassword:
      return l10n.errWeakPassword;
    case AuthErrorKind.userDisabled:
      return l10n.errUserDisabled;
    case AuthErrorKind.operationNotAllowed:
      return l10n.errOperationNotAllowed;
    case AuthErrorKind.tooManyRequests:
      return l10n.errTooManyRequests;
    case AuthErrorKind.network:
      return l10n.errNetwork;
    case AuthErrorKind.noCurrentUser:
      return l10n.errNoCurrentUser;
    case AuthErrorKind.providerAlreadyLinked:
      return l10n.errProviderAlreadyLinked;
    case AuthErrorKind.googleCancelled:
      return l10n.errGoogleCancelled;
    case AuthErrorKind.googleNotConfigured:
      return l10n.errGoogleNotConfigured;
    case AuthErrorKind.unknown:
      return l10n.errUnknown;
  }
}

String directChatErrorText(AppLocalizations l10n, DirectChatError error) {
  switch (error) {
    case DirectChatError.notReady:
      return l10n.dcErrNotReady;
    case DirectChatError.cannotResend:
      return l10n.dcErrCannotResend;
    case DirectChatError.sendFailed:
      return l10n.dcErrSendFailed;
    case DirectChatError.blocked:
      return l10n.mediaBlocked;
    case DirectChatError.editOwnOnly:
      return l10n.dcErrEditOwnOnly;
    case DirectChatError.emptyMessage:
      return l10n.dcErrEmptyMessage;
    case DirectChatError.editFailed:
      return l10n.dcErrEditFailed;
    case DirectChatError.deleteOwnOnly:
      return l10n.dcErrDeleteOwnOnly;
    case DirectChatError.deleteFailed:
      return l10n.dcErrDeleteFailed;
    case DirectChatError.pinFailed:
      return l10n.dcErrPinFailed;
    case DirectChatError.nothingToForward:
      return l10n.dcErrNothingToForward;
    case DirectChatError.forwardToSelf:
      return l10n.dcErrForwardToSelf;
    case DirectChatError.forwardFailed:
      return l10n.dcErrForwardFailed;
    case DirectChatError.loadFailed:
      return l10n.dcErrLoadFailed;
    case DirectChatError.openFailed:
      return l10n.dcErrOpenFailed;
  }
}

String presenceText(BuildContext context, PresenceStatus status) {
  final l10n = context.l10n;
  final at = status.at;
  switch (status.kind) {
    case PresenceKind.online:
      return l10n.presenceOnline;
    case PresenceKind.offline:
      return l10n.presenceOffline;
    case PresenceKind.lastSeenToday:
      return l10n.presenceLastSeenToday(formatClock(context, at!));
    case PresenceKind.lastSeenYesterday:
      return l10n.presenceLastSeenYesterday(formatClock(context, at!));
    case PresenceKind.lastSeenOn:
      return l10n.presenceLastSeenOn(formatDate(context, at!), formatClock(context, at));
  }
}

String languageSaveText(AppLocalizations l10n, LanguageSaveResult result) {
  switch (result) {
    case LanguageSaveResult.synced:
      return l10n.languageSaved;
    case LanguageSaveResult.deviceOnly:
      return l10n.languageSavedPartly;
    case LanguageSaveResult.notSaved:
    case LanguageSaveResult.invalid:
      return l10n.languageSaveFailed;
  }
}

/// Visible name of a group discovery category. Unknown ids count as "general".
String groupCategoryLabel(AppLocalizations l10n, String id) {
  switch (GroupCategories.normalize(id)) {
    case GroupCategories.fitness:
      return l10n.categoryFitness;
    case GroupCategories.sports:
      return l10n.categorySports;
    case GroupCategories.games:
      return l10n.categoryGames;
    case GroupCategories.education:
      return l10n.categoryEducation;
    case GroupCategories.social:
      return l10n.categorySocial;
    case GroupCategories.other:
      return l10n.categoryOther;
    case GroupCategories.general:
    default:
      return l10n.categoryGeneral;
  }
}
