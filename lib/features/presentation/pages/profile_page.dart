import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:self_host_group_chat_app/features/data/remote/data_sources/storage_provider.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/user_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/user/user_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/profile_widget.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Profile editing: photo, name and status. Account actions (language, linking,
/// sign-out) live in AccountPage.
///
/// [standalone] wraps the page in a Scaffold with an app bar, for when it is opened
/// from the account page instead of as a tab.
class ProfilePage extends StatefulWidget {
  final String uid;
  final bool standalone;

  const ProfilePage({Key? key, required this.uid, this.standalone = false}) : super(key: key);

  @override
  _ProfilePageState createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _statusController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  File? _image;
  String? _profileUrl;
  int? _avatarIndex;
  bool _uploadingImage = false;
  bool _savingProfile = false;

  /// Text fields are filled from Firestore once, so a live update does not erase
  /// what the user is typing.
  bool _fieldsFilled = false;

  final picker = ImagePicker();

  @override
  void dispose() {
    _nameController.dispose();
    _statusController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickImage() async {
    if (_uploadingImage) return;
    final l10n = context.l10n;
    try {
      final pickedFile = await picker.getImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1200,
      );
      if (pickedFile == null || !mounted) return;

      // Upload the selected gallery image directly. Bypassing the native
      // crop activity avoids the Android crash that closes the whole app
      // after confirming the crop. The avatar is clipped to a circle in UI.
      final selected = File(pickedFile.path);
      setState(() => _uploadingImage = true);

      // Upload only the cropped avatar. Keep the previous saved URL until the
      // new upload has completed successfully.
      final uploadedUrl = await StorageProviderRemoteDataSource.uploadFile(file: selected);
      if (!mounted) return;

      // Persist the avatar immediately. Previously the UI said the photo was
      // uploaded, but the user had to press the separate Save button before the
      // profile URL reached Firestore.
      final saved = await context.read<UserCubit>().getUpdateUser(
            user: UserEntity(uid: widget.uid, profileUrl: uploadedUrl),
          );
      if (!saved) {
        throw StateError('The photo uploaded but the profile URL could not be saved');
      }
      if (!mounted) return;
      setState(() {
        _image = selected;
        _profileUrl = uploadedUrl;
        _uploadingImage = false;
      });
      _snack(l10n.profilePhotoUploaded);
    } catch (error) {
      print('[EGYMT profile] image selection/upload failed: $error');
      if (!mounted) return;
      setState(() => _uploadingImage = false);
      final detail = error.toString();
      final shortDetail = detail.length > 110 ? detail.substring(0, 110) : detail;
      _snack('${l10n.profilePhotoFailed}: $shortDetail');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final body = BlocBuilder<UserCubit, UserState>(
      builder: (context, userState) {
        if (userState is UserLoaded) return _profileWidget(userState.users);
        if (userState is UserFailure) return loadErrorView(l10n.profileLoadFailed);
        return EgymtLoading();
      },
    );
    if (!widget.standalone) return body;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.editProfile)),
      body: body,
    );
  }

  Future<void> _chooseLocalAvatar() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: egBlack,
      builder: (sheetContext) => SizedBox(
        height: 360,
        child: GridView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 12,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemBuilder: (_, index) {
            final avatar = index + 1;
            final assetPath = 'assets/avatars/avatar_' + avatar.toString().padLeft(2, '0') + '.png';
            return InkWell(
              borderRadius: BorderRadius.circular(48),
              onTap: () => Navigator.pop(sheetContext, avatar),
              child: ClipOval(
                child: Image.asset(
                  assetPath,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: egSurface,
                    child: Icon(Icons.person, color: egMuted, size: 34),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    if (selected == null || !mounted) return;

    final saved = await context.read<UserCubit>().getUpdateUser(
      user: UserEntity(uid: widget.uid, avatarIndex: selected, profileUrl: ''),
    );
    if (!mounted) return;
    if (saved) {
      setState(() {
        _avatarIndex = selected;
        _profileUrl = '';
        _image = null;
      });
      _snack(isArabic ? 'تم تغيير الأفاتار' : 'Avatar updated');
    } else {
      _snack(isArabic ? 'تعذر حفظ الأفاتار' : 'Could not save avatar');
    }
  }

  Widget _profileWidget(List<UserEntity> users) {
    final l10n = context.l10n;
    final user = users.firstWhere((u) => u.uid == widget.uid, orElse: () => UserModel());
    if (!_fieldsFilled && user.uid.isNotEmpty) {
      _fieldsFilled = true;
      _nameController.text = user.name;
      _statusController.text = user.customStatus;
    }
    _emailController.text = user.email;
    _profileUrl ??= user.profileUrl;
    _avatarIndex ??= user.avatarIndex;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: GestureDetector(
                onTap: _pickImage,
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          padding: EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: egOrange, width: 2),
                          ),
                          child: ClipOval(
                            child: SizedBox(
                              width: 96,
                              height: 96,
                              child: profileWidget(
                                imageUrl: (_profileUrl ?? user.profileUrl).isEmpty ? null : (_profileUrl ?? user.profileUrl),
                                image: _image,
                                avatarIndex: _avatarIndex ?? user.avatarIndex,
                              ),
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          bottom: 0,
                          end: 0,
                          child: Container(
                            padding: EdgeInsets.all(6),
                            decoration: BoxDecoration(color: egOrange, shape: BoxShape.circle),
                            child: Icon(Icons.camera_alt, size: 16, color: Colors.black),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 10),
                    Text(
                      _uploadingImage ? l10n.profileUploadingPhoto : l10n.profileChangePhoto,
                      style: TextStyle(fontSize: 14, color: egOrange, fontWeight: FontWeight.w600),
                    ),
                    SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _uploadingImage ? null : _chooseLocalAvatar,
                      icon: Icon(Icons.face_retouching_natural, size: 18),
                      label: Text(Localizations.localeOf(context).languageCode == 'ar'
                          ? 'اختيار أفاتار'
                          : 'Choose avatar'),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 28),
            EgymtSectionTitle(l10n.profileSectionAccount),
            SizedBox(height: 8),
            EgymtCard(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.profileYourId, style: TextStyle(color: egMuted, fontSize: 12)),
                        SizedBox(height: 4),
                        SelectableText(
                          user.publicId.isEmpty ? l10n.idAssigning : user.publicId,
                          style: TextStyle(
                            color: egText,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: egOrange,
                      side: BorderSide(color: egOrange.withOpacity(0.55)),
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: user.publicId.isEmpty
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: user.publicId));
                            _snack(l10n.profileIdCopied);
                          },
                    icon: Icon(Icons.copy, size: 17),
                    label: Text(l10n.profileCopyId, style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            EgymtField(
              controller: _nameController,
              hint: l10n.profileUsernameHint,
              icon: Icons.person_outline,
            ),
            SizedBox(height: 12),
            EgymtField(
              controller: _emailController,
              hint: l10n.authEmailHint,
              icon: Icons.mail_outline,
              readOnly: true,
            ),
            SizedBox(height: 12),
            EgymtField(
              controller: _statusController,
              hint: l10n.profileStatusHint,
              icon: Icons.chat_bubble_outline,
            ),
            SizedBox(height: 24),
            EgymtButton(
              label: l10n.save,
              busy: _savingProfile,
              onTap: _uploadingImage ? null : _updateProfile,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _updateProfile() async {
    if (_savingProfile || _uploadingImage) return;
    final l10n = context.l10n;
    final name = _nameController.text.trim();
    if (name.isEmpty || name.length > 40) {
      _snack(l10n.profileNameInvalid);
      return;
    }

    setState(() => _savingProfile = true);
    try {
      final saved = await context.read<UserCubit>().getUpdateUser(
            user: UserEntity(
              uid: widget.uid,
              name: name,
              status: _statusController.text.trim(),
              profileUrl: _profileUrl ?? '',
            ),
          );
      if (saved) {
        setState(() => _image = null);
        _snack(l10n.profileSaved);
      } else {
        _snack(l10n.profileSaveFailed);
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }
}
