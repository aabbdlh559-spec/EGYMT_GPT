import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/data/auth/auth_error_messages.dart';
import 'package:self_host_group_chat_app/features/data/users/user_directory_service.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/auth/auth_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/theme/egymt_theme_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/user/user_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/link_account_dialog.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/profile_page.dart';
import 'package:self_host_group_chat_app/features/presentation/pages/super_admin_page.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/common.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Account hub: identity, language, linking (email / Google), switching and sign-out.
/// The Google row appears only when the build enables Google sign-in.
class AccountPage extends StatefulWidget {
  final String uid;

  const AccountPage({Key? key, required this.uid}) : super(key: key);

  @override
  _AccountPageState createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  bool _savingLanguage = false;
  bool _linkingGoogle = false;
  bool _savingDiscoverable = false;

  UserEntity? _findUser(UserState state) {
    if (state is! UserLoaded) return null;
    for (final user in state.users) {
      if (user.uid == widget.uid) return user;
    }
    return null;
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _setDiscoverable(bool value) async {
    if (_savingDiscoverable) return;
    final l10n = context.l10n;
    setState(() => _savingDiscoverable = true);
    try {
      await UserDirectoryService(FirebaseFirestore.instance).setDiscoverable(widget.uid, value);
      _snack(value ? l10n.privacyDiscoverableOn : l10n.privacyDiscoverableOff);
    } catch (_) {
      _snack(l10n.errUnknown);
    } finally {
      if (mounted) setState(() => _savingDiscoverable = false);
    }
  }

  /// Whether other people can find the user by NAME in "Find friends". Looking the
  /// user up by their exact user ID still works either way.
  Widget _privacyCard(UserEntity? user) {
    final l10n = context.l10n;
    return EgymtCard(
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        activeColor: egOrange,
        title: Text(
          l10n.privacyDiscoverableTitle,
          style: TextStyle(color: egText, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          l10n.privacyDiscoverableBody,
          style: TextStyle(color: egMuted, fontSize: 13, height: 1.4),
        ),
        value: user?.discoverable ?? true,
        onChanged: (user == null || _savingDiscoverable) ? null : _setDiscoverable,
      ),
    );
  }

  Future<void> _changeLanguage(String code) async {
    if (_savingLanguage) return;
    setState(() => _savingLanguage = true);
    final result = await context.read<LocaleCubit>().setLanguage(widget.uid, code);
    if (!mounted) return;
    setState(() => _savingLanguage = false);
    _snack(languageSaveText(context.l10n, result));
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    bool danger = false,
  }) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: egCharcoal,
        title: Text(title, style: TextStyle(color: egText)),
        content: Text(body, style: TextStyle(color: egMuted, height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel, style: TextStyle(color: egMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action, style: TextStyle(color: danger ? egError : egOrange)),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  Future<void> _confirmSignOut() async {
    final l10n = context.l10n;
    final isGuest = FirebaseAuth.instance.currentUser?.isAnonymous ?? true;
    final ok = await _confirm(
      title: l10n.signOutTitle,
      body: isGuest ? l10n.signOutGuestWarning : l10n.signOutLinkedWarning,
      action: l10n.signOut,
      danger: true,
    );
    if (!ok) return;
    try {
      await context.read<AuthCubit>().signOut();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      _snack(l10n.signOutFailed);
    }
  }

  Future<void> _confirmSwitch() async {
    final l10n = context.l10n;
    final ok = await _confirm(
      title: l10n.switchAccountTitle,
      body: l10n.switchAccountBody,
      action: l10n.continueAction,
    );
    if (!ok) return;
    try {
      await context.read<AuthCubit>().switchToExistingAccount();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      _snack(l10n.switchAccountFailed);
    }
  }

  Future<void> _linkEmail() async {
    final linked = await showDialog<bool>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: BlocProvider.of<AuthCubit>(context),
        child: LinkAccountDialog(),
      ),
    );
    if (linked == true && mounted) {
      setState(() {});
      _snack(context.l10n.linkSuccess);
    }
  }

  Future<void> _linkGoogle() async {
    if (_linkingGoogle) return;
    setState(() => _linkingGoogle = true);
    final l10n = context.l10n;
    try {
      await context.read<AuthCubit>().linkWithGoogle();
      _snack(l10n.linkSuccess);
    } on FirebaseAuthException catch (error) {
      final kind = AuthErrors.fromLinkCode(error.code);
      if (kind != AuthErrorKind.googleCancelled) _snack(authErrorText(l10n, kind));
    } catch (_) {
      _snack(authErrorText(l10n, AuthErrorKind.unknown));
    } finally {
      if (mounted) setState(() => _linkingGoogle = false);
    }
  }

  Widget _header(UserEntity? user) {
    final l10n = context.l10n;
    final name = (user?.name ?? '').trim();
    final publicId = user?.publicId ?? '';
    return EgymtCard(
      padding: EdgeInsets.all(18),
      child: Row(
        children: [
          EgymtAvatar(imageUrl: user?.profileUrl, avatarIndex: user?.avatarIndex, size: 64),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? l10n.unnamedUser : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: egText, fontSize: 18, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 6),
                Text(
                  '${l10n.userIdLabel}: ${publicId.isEmpty ? l10n.idAssigning : publicId}',
                  style: TextStyle(color: egMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _languageOption({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: egSurface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _savingLanguage || selected ? null : onTap,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? egOrange : egBorder, width: selected ? 1.5 : 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (selected) ...[
                  Icon(Icons.check_circle, size: 18, color: egOrange),
                  SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? egOrange : egText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _themeChoiceTile({
    required String label,
    required EgymtThemeChoice choice,
    required EgymtThemeChoice selected,
  }) {
    final active = choice == selected;
    final accent = choice == EgymtThemeChoice.orange
        ? const Color(0xFFFF6A13)
        : choice == EgymtThemeChoice.blue
            ? const Color(0xFF258BFF)
            : choice == EgymtThemeChoice.pink
                ? const Color(0xFFFF4F9A)
                : const Color(0xFFF4F4F4);
    return Material(
      color: egSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: active ? null : () => context.read<EgymtThemeCubit>().setTheme(choice),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? egOrange : egBorder, width: active ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Icon(active ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: active ? egOrange : egMuted, size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Text(label, style: TextStyle(
                  color: active ? egOrange : egText,
                  fontWeight: FontWeight.w600,
                )),
              ),
              Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: const Color(0xFF080808),
                  shape: BoxShape.circle,
                  border: Border.all(color: egBorder),
                ),
              ),
              SizedBox(width: 5),
              Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: egBorder),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _themeCard(Locale locale, EgymtThemeChoice selected) {
    final isArabic = locale.languageCode == 'ar';
    return EgymtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _themeChoiceTile(
            label: isArabic ? 'الأسود والبرتقالي' : 'Black & Orange',
            choice: EgymtThemeChoice.orange,
            selected: selected,
          ),
          SizedBox(height: 10),
          _themeChoiceTile(
            label: isArabic ? 'الأسود والأبيض' : 'Black & White',
            choice: EgymtThemeChoice.monochrome,
            selected: selected,
          ),
          SizedBox(height: 10),
          _themeChoiceTile(
            label: isArabic ? 'الأسود والأزرق' : 'Black & Blue',
            choice: EgymtThemeChoice.blue,
            selected: selected,
          ),
          SizedBox(height: 10),
          _themeChoiceTile(
            label: isArabic ? 'الأسود والوردي' : 'Black & Pink',
            choice: EgymtThemeChoice.pink,
            selected: selected,
          ),
        ],
      ),
    );
  }

  Widget _securityCard() {
    final l10n = context.l10n;
    final firebaseUser = FirebaseAuth.instance.currentUser;
    final isGuest = firebaseUser?.isAnonymous ?? true;
    final email = firebaseUser?.email ?? '';
    final googleOn = context.read<AuthCubit>().googleGateway.isConfigured;

    return EgymtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isGuest
                ? l10n.securityGuestDescription
                : (email.isEmpty ? l10n.securityLinkedNoEmail : l10n.securityLinkedDescription(email)),
            style: TextStyle(color: egMuted, height: 1.5),
          ),
          if (isGuest) ...[
            SizedBox(height: 16),
            EgymtButton(label: l10n.linkAccount, icon: Icons.link, onTap: _linkEmail),
            if (googleOn) ...[
              SizedBox(height: 12),
              EgymtButton(
                label: l10n.linkGoogle,
                icon: Icons.account_circle_outlined,
                outlined: true,
                busy: _linkingGoogle,
                onTap: _linkGoogle,
              ),
            ],
            SizedBox(height: 12),
            EgymtButton(
              label: l10n.switchAccount,
              icon: Icons.login,
              outlined: true,
              onTap: _confirmSwitch,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.accountTitle)),
      body: BlocBuilder<LocaleCubit, Locale>(
        builder: (context, locale) => BlocBuilder<UserCubit, UserState>(
          builder: (context, userState) {
            final user = _findUser(userState);
            return SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(user),
                    SizedBox(height: 28),
                    EgymtSectionTitle(l10n.languageSection),
                    SizedBox(height: 10),
                    Row(
                      children: [
                        _languageOption(
                          label: l10n.languageEnglish,
                          selected: locale.languageCode == 'en',
                          onTap: () => _changeLanguage('en'),
                        ),
                        SizedBox(width: 10),
                        _languageOption(
                          label: l10n.languageArabic,
                          selected: locale.languageCode == 'ar',
                          onTap: () => _changeLanguage('ar'),
                        ),
                      ],
                    ),
                    SizedBox(height: 28),
                    EgymtSectionTitle(locale.languageCode == 'ar' ? 'ألوان التطبيق' : 'App colors'),
                    SizedBox(height: 10),
                    BlocBuilder<EgymtThemeCubit, EgymtThemeChoice>(
                      builder: (context, selectedTheme) => _themeCard(locale, selectedTheme),
                    ),
                    SizedBox(height: 28),
                    EgymtSectionTitle(l10n.securitySection),
                    SizedBox(height: 10),
                    _securityCard(),
                    StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('adminUsers')
                          .doc(widget.uid)
                          .snapshots(),
                      builder: (context, adminSnapshot) {
                        final isSuperAdmin = adminSnapshot.data?.data()?['role'] == 'superadmin';
                        if (!isSuperAdmin) return SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(height: 24),
                            EgymtSectionTitle(
                              locale.languageCode == 'ar' ? 'إدارة التطبيق' : 'App administration',
                            ),
                            SizedBox(height: 10),
                            EgymtButton(
                              label: locale.languageCode == 'ar'
                                  ? 'لوحة تحكم الأدمن'
                                  : 'Super Admin Dashboard',
                              icon: Icons.admin_panel_settings_outlined,
                              onTap: () => push(
                                context: context,
                                widget: SuperAdminPage(currentUid: widget.uid),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    SizedBox(height: 28),
                    EgymtSectionTitle(l10n.privacySection),
                    SizedBox(height: 10),
                    _privacyCard(user),
                    SizedBox(height: 28),
                    EgymtSectionTitle(l10n.accountActions),
                    SizedBox(height: 10),
                    EgymtButton(
                      label: l10n.editProfile,
                      icon: Icons.edit_outlined,
                      outlined: true,
                      onTap: () => push(
                        context: context,
                        widget: ProfilePage(uid: widget.uid, standalone: true),
                      ),
                    ),
                    SizedBox(height: 12),
                    EgymtButton(
                      label: l10n.signOut,
                      icon: Icons.logout,
                      outlined: true,
                      danger: true,
                      onTap: _confirmSignOut,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
