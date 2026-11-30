import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:self_host_group_chat_app/features/data/groups/group_lists.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';

class GroupModel extends GroupEntity {

  GroupModel({
    final String groupName="",
    final String groupProfileImage="",
    final int groupEmblemIndex=0,
    final String joinUsers="",
    final String limitUsers="",
    final String uid="",
    final Timestamp? creationTime,
    final String groupId="",
    final String lastMessage="",
    final String joinMode="approval",
    final bool readOnly=false,
    final bool disabled=false,
    final String category="general",
  }):super(
    groupName: groupName,
    creationTime: creationTime,
    groupId: groupId,
    groupProfileImage: groupProfileImage,
    groupEmblemIndex: groupEmblemIndex,
    joinUsers: joinUsers,
    limitUsers: limitUsers,
    uid: uid,
    lastMessage: lastMessage,
    joinMode: joinMode,
    readOnly: readOnly,
    disabled: disabled,
    category: category,
  );


  factory GroupModel.fromSnapshot(DocumentSnapshot snapshot) {
    final data = (snapshot.data() as Map<String, dynamic>?) ?? <String, dynamic>{};
    final created = data['creationTime'];
    return GroupModel(
      groupName: _text(data, 'groupName'),
      creationTime: created is Timestamp ? created : null,
      groupId: _text(data, 'groupId', snapshot.id),
      groupProfileImage: _text(data, 'groupProfileImage'),
      groupEmblemIndex: data['groupEmblemIndex'] is int ? data['groupEmblemIndex'] as int : 0,
      joinUsers: _text(data, 'joinUsers'),
      limitUsers: _text(data, 'limitUsers'),
      lastMessage: _text(data, 'lastMessage'),
      uid: _text(data, 'uid'),
      joinMode: _text(data, 'joinMode', 'approval'),
      readOnly: data['readOnly'] == true,
      disabled: data['disabled'] == true,
      category: GroupCategories.normalize(data['category'] is String ? data['category'] as String : null),
    );
  }

  static String _text(Map<String, dynamic> data, String key, [String fallback = ""]) {
    final value = data[key];
    return value is String ? value : fallback;
  }

  Map<String, dynamic> toDocument() {
    return {
      "groupName": groupName,
      "creationTime": creationTime,
      "groupId": groupId,
      "groupProfileImage": groupProfileImage,
      "groupEmblemIndex": groupEmblemIndex,
      "joinUsers": joinUsers,
      "limitUsers": limitUsers,
      "lastMessage": lastMessage,
      "uid": uid,
      "joinMode": joinMode,
      "readOnly": readOnly,
      "disabled": disabled,
      "category": category,
    };
  }
}
