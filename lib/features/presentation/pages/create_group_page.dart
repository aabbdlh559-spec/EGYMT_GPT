import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/group/group_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

class CreateGroupPage extends StatefulWidget {
  final String uid;

  const CreateGroupPage({Key? key, required this.uid}) : super(key: key);

  @override
  _CreateGroupPageState createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  static const List<String> _groupEmblems = [
    'assets/group_emblems/01_wings_of_freedom.png',
    'assets/group_emblems/02_garrison_rose.png',
    'assets/group_emblems/03_military_police_unicorn.png',
    'assets/group_emblems/04_cadet_corps_swords.png',
    'assets/group_emblems/05_the_walls.png',
    'assets/group_emblems/06_odm_gear_blades.png',
    'assets/group_emblems/07_basement_key.png',
    'assets/group_emblems/08_titans_crest.png',
  ];
  // The selected bundled asset path is saved as the group's image identifier.
  int _selectedEmblemIndex = 0;
  final TextEditingController _groupNameController = TextEditingController();
  final TextEditingController _limitController = TextEditingController();
  bool _creating = false;
  String _joinMode = "approval";
  String _category = GroupCategories.general;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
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
              Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      _groupEmblems[_selectedEmblemIndex],
                      width: 104,
                      height: 104,
                      fit: BoxFit.cover,
                    ),
                  ),
                  SizedBox(height: 10),
                  Text(
                    l10n.createGroupAddImage,
                    style: TextStyle(fontSize: 14, color: egOrange, fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (int index = 0; index < _groupEmblems.length; index++)
                        GestureDetector(
                          onTap: _creating ? null : () => setState(() => _selectedEmblemIndex = index),
                          child: Container(
                            width: 64,
                            height: 64,
                            padding: EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _selectedEmblemIndex == index ? egOrange : egBorder,
                                width: _selectedEmblemIndex == index ? 2.5 : 1,
                              ),
                            ),
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.asset(
                                    _groupEmblems[index],
                                    width: 58,
                                    height: 58,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                if (_selectedEmblemIndex == index)
                                  PositionedDirectional(
                                    end: 2,
                                    top: 2,
                                    child: Container(
                                      padding: EdgeInsets.all(2),
                                      decoration: BoxDecoration(color: egOrange, shape: BoxShape.circle),
                                      child: Icon(Icons.check, size: 12, color: Colors.black),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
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
                onTap: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_creating) return;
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
          groupProfileImage: _groupEmblems[_selectedEmblemIndex],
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
