import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/data/remote/data_sources/storage_provider.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/group/group_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/profile_widget.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

class CreateGroupPage extends StatefulWidget {
  final String uid;

  const CreateGroupPage({Key? key, required this.uid}) : super(key: key);

  @override
  _CreateGroupPageState createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  final TextEditingController _groupNameController = TextEditingController();
  final TextEditingController _limitController = TextEditingController();
  File? _image;
  String? _profileUrl;
  bool _isUploadingImage = false;
  bool _creating = false;
  String _joinMode = "approval";
  String _category = GroupCategories.general;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickImage() async {
    if (_isUploadingImage) return;
    try {
      final pickedFile = await ImagePicker.platform.getImage(source: ImageSource.gallery);
      if (pickedFile == null) return;
      final file = File(pickedFile.path);
      setState(() {
        _image = file;
        _profileUrl = null;
        _isUploadingImage = true;
      });
      try {
        final url = await StorageProviderRemoteDataSource.uploadFile(file: file);
        if (!mounted) return;
        setState(() {
          _profileUrl = url;
          _isUploadingImage = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _profileUrl = '';
          _isUploadingImage = false;
        });
        _snack(context.l10n.createGroupImageFailed);
      }
    } catch (_) {
      _snack(context.l10n.createGroupImageFailed);
    }
  }

  @override
  void dispose() {
    _limitController.dispose();
    _groupNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.createGroupTitle)),
      body: SafeArea(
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
                          ClipOval(
                            child: SizedBox(
                              width: 96,
                              height: 96,
                              child: _image != null
                              ? profileWidget(image: _image)
                              : EgymtGroupEmblem(index: 1, imageUrl: _profileUrl, size: 96),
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
                        _isUploadingImage ? l10n.createGroupImageUploading : l10n.createGroupAddImage,
                        style: TextStyle(fontSize: 14, color: egOrange, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 28),
              EgymtField(
                controller: _groupNameController,
                hint: l10n.createGroupNameHint,
                icon: Icons.groups_outlined,
              ),
              SizedBox(height: 12),
              EgymtField(
                controller: _limitController,
                hint: l10n.createGroupLimitHint,
                icon: Icons.format_list_numbered,
                keyboardType: TextInputType.number,
              ),
              SizedBox(height: 20),
              Text(l10n.createGroupJoinModeTitle, style: TextStyle(color: egOrange, fontWeight: FontWeight.w700)),
              RadioListTile<String>(
                value: "approval",
                groupValue: _joinMode,
                title: Text(l10n.createGroupJoinModeApproval),
                subtitle: Text(l10n.createGroupJoinModeApprovalDescription),
                onChanged: _creating ? null : (value) => setState(() => _joinMode = value!),
                dense: true,
                contentPadding: EdgeInsets.zero,
              ),
              RadioListTile<String>(
                value: "inviteOnly",
                groupValue: _joinMode,
                title: Text(l10n.createGroupJoinModeInvite),
                subtitle: Text(l10n.createGroupJoinModeInviteDescription),
                onChanged: _creating ? null : (value) => setState(() => _joinMode = value!),
                dense: true,
                contentPadding: EdgeInsets.zero,
              ),
              SizedBox(height: 16),
              Text(l10n.createGroupCategoryTitle, style: TextStyle(color: egOrange, fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              Text(l10n.createGroupCategoryHint, style: TextStyle(color: egMuted, fontSize: 13)),
              SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final id in GroupCategories.all)
                    ChoiceChip(
                      label: Text(groupCategoryLabel(l10n, id)),
                      selected: _category == id,
                      onSelected: _creating ? null : (_) => setState(() => _category = id),
                    ),
                ],
              ),
              SizedBox(height: 28),
              EgymtButton(
                label: l10n.createGroupButton,
                busy: _creating,
                onTap: _isUploadingImage ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_creating || _isUploadingImage) return;
    final l10n = context.l10n;
    final name = _groupNameController.text.trim();
    final limitText = _limitController.text.trim();
    if (name.isEmpty) {
      _snack(l10n.createGroupEnterName);
      return;
    }
    if (limitText.isEmpty) {
      _snack(l10n.createGroupEnterLimit);
      return;
    }
    final limit = int.tryParse(limitText);
    if (limit == null || limit < 1) {
      _snack(l10n.createGroupLimitInvalid);
      return;
    }

    final cubit = BlocProvider.of<GroupCubit>(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _creating = true);
    try {
      await cubit.getCreateGroup(
        groupEntity: GroupEntity(
          lastMessage: '',
          uid: widget.uid,
          groupName: name,
          creationTime: Timestamp.now(),
          groupProfileImage: _profileUrl ?? '',
          joinUsers: '0',
          limitUsers: limit.toString(),
          joinMode: _joinMode,
          category: _category,
        ),
      );
      messenger.showSnackBar(SnackBar(content: Text(l10n.createGroupCreated(name))));
      navigator.pop();
    } catch (_) {
      if (mounted) {
        setState(() => _creating = false);
        _snack(l10n.createGroupFailed);
      }
    }
  }
}
