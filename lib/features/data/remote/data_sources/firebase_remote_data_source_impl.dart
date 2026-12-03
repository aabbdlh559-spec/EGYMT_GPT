import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/group_model.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/my_chat_model.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/text_message_model.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/user_model.dart';
import 'package:self_host_group_chat_app/features/domain/entities/engage_user_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/my_chat_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'firebase_remote_data_source.dart';

class FirebaseRemoteDataSourceImpl implements FirebaseRemoteDataSource {
  final FirebaseFirestore fireStore;
  final FirebaseAuth auth;

  String _verificationId = "";

  FirebaseRemoteDataSourceImpl(this.fireStore, this.auth);

  @override
  Future<void> getCreateCurrentUser(UserEntity user) async {
    final userCollection = fireStore.collection("users");
    final uid = await getCurrentUId();
    final userRef = userCollection.doc(uid);
    final existing = await userRef.get();

    // Only assign a random avatar once, when creating a new profile. Existing
    // users keep their saved avatar and profile fields across app launches.
    if (existing.exists) return;

    final newUser = UserModel(
      name: user.name,
      uid: uid,
      phoneNumber: user.phoneNumber,
      email: user.email,
      profileUrl: user.profileUrl,
      isOnline: user.isOnline,
      status: user.status,
      dob: user.dob,
      gender: user.gender,
      avatarIndex: Random().nextInt(12) + 1,
    ).toDocument();
    await userRef.set(newUser);
  }

  @override
  Future<String> getCurrentUId() async => auth.currentUser!.uid;

  @override
  Future<bool> isSignIn() async => auth.currentUser?.uid != null;

  @override
  Future<void> signInWithPhoneNumber(String pinCode) async {
    final AuthCredential authCredential = PhoneAuthProvider.credential(
        verificationId: _verificationId, smsCode: pinCode);
    await auth.signInWithCredential(authCredential);
  }

  @override
  Future<void> signOut() async {
    await auth.signOut();
  }

  @override
  Future<void> verifyPhoneNumber(String phoneNumber) async {
    final PhoneVerificationCompleted phoneVerificationCompleted =
        (AuthCredential authCredential) {
      print("phone is verified : token ${authCredential.token}");
    };
    final PhoneVerificationFailed phoneVerificationFailed =
        (FirebaseAuthException authCredential) {
      print("phone failed ${authCredential.message},${authCredential.code}");
    };
    final PhoneCodeAutoRetrievalTimeout phoneCodeAutoRetrievalTimeout =
        (String verificationId) {
      this._verificationId = verificationId;
      print("time out $verificationId");
    };
    final PhoneCodeSent phoneCodeSent =
        (String verificationID, [int? forceResendingToken]) {
      this._verificationId = verificationID;
      print("sendPhoneCode $verificationID");
    };

    auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: const Duration(seconds: 5),
        verificationCompleted: phoneVerificationCompleted,
        verificationFailed: phoneVerificationFailed,
        codeSent: phoneCodeSent,
        codeAutoRetrievalTimeout: phoneCodeAutoRetrievalTimeout);
  }

  @override
  Future<String> getChannelId(EngageUserEntity engageUserEntity) {
    final userCollectionRef = fireStore.collection("users");
    print(
        "uid ${engageUserEntity.uid} - otherUid ${engageUserEntity.otherUid}");
    return userCollectionRef
        .doc(engageUserEntity.uid)
        .collection('chatChannel')
        .doc(engageUserEntity.otherUid)
        .get()
        .then((chatChannelId) {
      if (chatChannelId.exists) {
        return chatChannelId.get('channelId');
      } else
        return Future.value(null);
    });
  }

  @override
  Stream<UserEntity?> getUser(String uid) {
    return fireStore.collection("users").doc(uid).snapshots().map<UserEntity?>(
          (doc) => doc.exists ? UserModel.fromSnapshot(doc) : null,
        );
  }

  @override
  Future<String> createOneToOneChatChannel(
      EngageUserEntity engageUserEntity) async {
    //User Collection Reference
    final userCollectionRef = fireStore.collection("users");

    final oneToOneChatChannelRef = fireStore.collection("OneToOneChatChannel");
    //ChatChannelMap
    userCollectionRef
        .doc(engageUserEntity.uid)
        .collection("chatChannel")
        .doc(engageUserEntity.otherUid)
        .get()
        .then((chatChannelDoc) {
      //Chat Channel exists
      if (chatChannelDoc.exists) {
        return chatChannelDoc.get('channelId');
      }

      final _chatChannelId = oneToOneChatChannelRef.doc().id;

      var channel = {'channelId': _chatChannelId};
      var channel1 = {
        'channelId': _chatChannelId,
      };

      oneToOneChatChannelRef.doc(_chatChannelId).set(channel);

      //currentUser
      userCollectionRef
          .doc(engageUserEntity.uid)
          .collection('chatChannel')
          .doc(engageUserEntity.otherUid)
          .set(channel);

      //otherUser
      userCollectionRef
          .doc(engageUserEntity.otherUid)
          .collection('chatChannel')
          .doc(engageUserEntity.uid)
          .set(channel);

      return _chatChannelId;
    });
    return Future.value("");
  }

  @override
  Future<void> sendTextMessage(
      TextMessageEntity textMessageEntity, String channelId) async {
    final messagesRef = fireStore
        .collection("groupChatChannel")
        .doc(channelId)
        .collection("messages");

    //MessageId
    final messageId = textMessageEntity.messageId ?? messagesRef.doc().id;

    final newMessage = TextMessageModel(
      content: textMessageEntity.content,
      messageId: messageId,
      receiverName: textMessageEntity.receiverName,
      recipientId: textMessageEntity.recipientId,
      senderId: textMessageEntity.senderId,
      senderName: textMessageEntity.senderName,
      time: textMessageEntity.time,
      type: textMessageEntity.type,
      replyTo: textMessageEntity.replyTo,
      edited: false,
      pinned: false,
    ).toDocument();
    // Use server time so messages are not filtered out by joinedAt when a
    // device clock is behind the server clock.
    newMessage['time'] = FieldValue.serverTimestamp();

    await messagesRef.doc(messageId).set(newMessage);
  }

  @override
  Future<void> editGroupMessage(String channelId, String messageId, String content) async {
    final text = content.trim();
    if (text.isEmpty) throw ArgumentError('Message cannot be empty');
    await fireStore
        .collection('groupChatChannel')
        .doc(channelId)
        .collection('messages')
        .doc(messageId)
        .update({
      'content': text,
      'edited': true,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteGroupMessage(String channelId, String messageId) async {
    await fireStore
        .collection('groupChatChannel')
        .doc(channelId)
        .collection('messages')
        .doc(messageId)
        .delete();
  }

  @override
  Stream<List<TextMessageEntity>> getMessages(String channelId) async* {
    final uid = auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to read group messages');
    final memberSnapshot = await fireStore
        .collection('groupChatChannel')
        .doc(channelId)
        .collection('members')
        .doc(uid)
        .get();
    final joinedAt = memberSnapshot.data()?['joinedAt'];
    if (!memberSnapshot.exists) {
      throw StateError('Group membership is required to read messages');
    }

    final messagesRef = fireStore
        .collection('groupChatChannel')
        .doc(channelId)
        .collection('messages');
    // New membership records are restricted to messages from their join time.
    // Legacy records without joinedAt keep access to their existing history.
    final Stream<QuerySnapshot<Map<String, dynamic>>> messageStream;
    if (joinedAt is Timestamp) {
      messageStream = messagesRef
          .where('time', isGreaterThanOrEqualTo: joinedAt)
          .orderBy('time')
          .snapshots();
    } else {
      messageStream = messagesRef.orderBy('time').snapshots(includeMetadataChanges: true);
    }
    yield* messageStream.map((querySnap) => querySnap.docs
        .map((queryDoc) => TextMessageModel.fromSnapshot(queryDoc))
        .toList());
  }

  @override
  Future<void> addToMyChat(MyChatEntity myChatEntity) async {
    final myChatRef = fireStore
        .collection("users")
        .doc(myChatEntity.senderUID)
        .collection("myChat");
    final otherChatRef = fireStore
        .collection("users")
        .doc(myChatEntity.recipientUID)
        .collection("myChat");

    final myNewChatCurrentUser = MyChatModel(
      channelId: myChatEntity.channelId,
      senderName: myChatEntity.senderName,
      time: myChatEntity.time,
      recipientName: myChatEntity.recipientName,
      recipientPhoneNumber: myChatEntity.recipientPhoneNumber,
      recipientUID: myChatEntity.recipientUID,
      senderPhoneNumber: myChatEntity.senderPhoneNumber,
      senderUID: myChatEntity.senderUID,
      profileUrl: myChatEntity.profileUrl,
      isArchived: myChatEntity.isArchived,
      isRead: myChatEntity.isRead,
      recentTextMessage: myChatEntity.recentTextMessage,
      subjectName: myChatEntity.subjectName,
    ).toDocument();
    final myNewChatOtherUser = MyChatModel(
      channelId: myChatEntity.channelId,
      senderName: myChatEntity.recipientName,
      time: myChatEntity.time,
      recipientName: myChatEntity.senderName,
      recipientPhoneNumber: myChatEntity.senderPhoneNumber,
      recipientUID: myChatEntity.senderUID,
      senderPhoneNumber: myChatEntity.recipientPhoneNumber,
      senderUID: myChatEntity.recipientUID,
      profileUrl: myChatEntity.profileUrl,
      isArchived: myChatEntity.isArchived,
      isRead: myChatEntity.isRead,
      recentTextMessage: myChatEntity.recentTextMessage,
      subjectName: myChatEntity.subjectName,
    ).toDocument();
    myChatRef.doc(myChatEntity.recipientUID).get().then((myChatDoc) {
      if (!myChatDoc.exists) {
        myChatRef.doc(myChatEntity.recipientUID).set(myNewChatCurrentUser);
        otherChatRef.doc(myChatEntity.senderUID).set(myNewChatOtherUser);
        return;
      } else {
        print("update");
        myChatRef.doc(myChatEntity.recipientUID).update(myNewChatCurrentUser);
        otherChatRef.doc(myChatEntity.senderUID).set(myNewChatOtherUser);

        return;
      }
    });
  }

  @override
  Stream<List<MyChatEntity>> getMyChat(String uid) {
    final myChatRef =
        fireStore.collection("users").doc(uid).collection("myChat");

    return myChatRef.orderBy('time', descending: true).snapshots().map(
      (querySnapshot) {
        return querySnapshot.docs.map((queryDocumentSnapshot) {
          return MyChatModel.fromSnapshot(queryDocumentSnapshot);
        }).toList();
      },
    );
  }

  @override
  Future<void> createNewGroup(
      MyChatEntity myChatEntity, List<String> selectUserList) async {
    print("createNewGroup ${myChatEntity.channelId}");
    print(myChatEntity.senderUID);
    await _createGroup(myChatEntity, selectUserList);
    // final myChatRef = fireStore
    //     .collection("users")
    //     .doc(myChatEntity.senderUID)
    //     .collection("myChat");
    //
    // final groupChatRef = fireStore.collection("groupChatChannel");
    // var channel = {'channelId': myChatEntity.channelId};
    //
    //
    // await groupChatRef.doc(myChatEntity.channelId).set(channel).then((value)async {
    //
    //
    //
    //   // myChatRef.doc(myChatEntity.channelId).set(myNewChatCurrentUser).catchError((error) {
    //   //   print(error);
    //   // });
    // });
    /*
        user -> uid -> myChatCollection ->  xyzGroup
        */
    // selectUserList.forEach((otherUid) {
    //   otherChatRef.doc(otherUid)
    //       .collection("myChat")
    //       .doc(myChatEntity.channelId)
    //       .set(myNewChatCurrentUser);
    // });
    return;
  }

  _createGroup(MyChatEntity myChatEntity, List<String> selectUserList) async {
    final myNewChatCurrentUser = MyChatModel(
      channelId: myChatEntity.channelId,
      senderName: myChatEntity.senderName,
      time: myChatEntity.time,
      recipientName: myChatEntity.recipientName,
      recipientPhoneNumber: myChatEntity.recipientPhoneNumber,
      recipientUID: myChatEntity.recipientUID,
      senderPhoneNumber: myChatEntity.senderPhoneNumber,
      senderUID: myChatEntity.senderUID,
      profileUrl: myChatEntity.profileUrl,
      isArchived: myChatEntity.isArchived,
      isRead: myChatEntity.isRead,
      recentTextMessage: myChatEntity.recentTextMessage,
      subjectName: myChatEntity.subjectName,
    ).toDocument();
    print("sender Id ${myChatEntity.senderUID}");
    await fireStore
        .collection("users")
        .doc(myChatEntity.senderUID)
        .collection("myChat")
        .doc(myChatEntity.channelId)
        .set(myNewChatCurrentUser)
        .then((value) {
      print("data created");
    }).catchError((error) {
      print("dataError $error");
    });
  }

  @override
  Future<void> forgotPassword(String email) async {
    await auth.sendPasswordResetEmail(email: email);
  }

  @override
  Future<void> signIn(UserEntity user) async {
    await auth.signInWithEmailAndPassword(
        email: user.email, password: user.password);
  }

  @override
  Future<void> signUp(UserEntity user) async {
    await auth.createUserWithEmailAndPassword(
        email: user.email, password: user.password);
  }

  @override
  Future<void> getUpdateUser(UserEntity user) async {
    Map<String, dynamic> userInformation = Map();
    print(user.name);
    final userCollection = fireStore.collection("users");

    // A local-avatar selection explicitly clears a previous uploaded photo.
    if (user.avatarIndex != null) {
      userInformation['profileUrl'] = user.profileUrl;
      final avatarIndex = user.avatarIndex;
      if (avatarIndex != null && avatarIndex >= 1 && avatarIndex <= 12) {
        userInformation['avatarIndex'] = avatarIndex;
      }
    } else if (user.profileUrl != "") {
      userInformation['profileUrl'] = user.profileUrl;
      // A newly uploaded photo replaces a previously selected bundled avatar.
      userInformation['avatarIndex'] = FieldValue.delete();
    }
    if (user.status != null && user.status != "")
      userInformation['status'] = user.status;
    if (user.phoneNumber != null && user.phoneNumber != "")
      userInformation["phoneNumber"] = user.phoneNumber;
    if (user.name != null && user.name != "")
      userInformation["name"] = user.name;

    if (userInformation.isEmpty) {
      throw StateError("There are no profile changes to save");
    }
    await userCollection.doc(user.uid).update(userInformation);
  }

  @override
  Future<void> getCreateGroup(GroupEntity groupEntity) async {
    final uid = auth.currentUser?.uid;
    if (uid == null || uid != groupEntity.uid) {
      throw StateError("A signed-in user can only create a group for themselves");
    }

    final groupCollection = fireStore.collection("groups");
    final groupId = groupCollection.doc().id;
    final groupRef = groupCollection.doc(groupId);

    final newGroup = GroupModel(
      groupId: groupId,
      uid: uid,
      limitUsers: groupEntity.limitUsers,
      joinUsers: groupEntity.joinUsers,
      groupProfileImage: groupEntity.groupProfileImage,
      creationTime: groupEntity.creationTime,
      groupName: groupEntity.groupName,
      lastMessage: groupEntity.lastMessage,
      joinMode: groupEntity.joinMode,
      category: groupEntity.category,
    ).toDocument();

    // Keep these writes sequential until the deployed Firestore rules are
    // confirmed to use getAfter() for documents created in the same batch.
    // The current rules check groupExists() before allowing channel membership.
    await groupRef.set(newGroup);
    await fireStore.collection("groupChatChannel").doc(groupId).set({
      "groupChannelId": groupId,
    });
    await fireStore
        .collection("groupChatChannel")
        .doc(groupId)
        .collection("members")
        .doc(uid)
        .set({
      "uid": uid,
      "role": "owner",
      "joinedAt": FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> joinGroup(GroupEntity groupEntity) async {
    final uid = auth.currentUser?.uid;
    if (uid == null) {
      throw StateError("Sign in before joining a group");
    }

    final groupId = groupEntity.groupId;
    final groupRef = fireStore.collection("groups").doc(groupId);
    final groupSnapshot = await groupRef.get();
    if (!groupSnapshot.exists) {
      throw StateError("This group no longer exists");
    }

    // Membership is granted only by the owner/approved invite or request flow.
    // This method is retained for compatibility, but it must not self-enroll
    // an arbitrary signed-in user into a group.
    final memberRef = fireStore
        .collection("groupChatChannel")
        .doc(groupId)
        .collection("members")
        .doc(uid);
    final memberSnapshot = await memberRef.get();
    if (!memberSnapshot.exists) {
      throw StateError("Group membership requires an invitation or approval");
    }
  }

  @override
  Future<void> updateGroup(GroupEntity groupEntity) async {
    Map<String, dynamic> groupInformation = Map();

    final userCollection = fireStore.collection("groups");

    if (groupEntity.groupProfileImage != null &&
        groupEntity.groupProfileImage != "")
      groupInformation['groupProfileImage'] = groupEntity.groupProfileImage;
    if (groupEntity.groupName != null && groupEntity.groupName != "")
      groupInformation["groupName"] = groupEntity.groupName;
    if (groupEntity.lastMessage != null && groupEntity.lastMessage != "")
      groupInformation["lastMessage"] = groupEntity.lastMessage;
    if (groupEntity.creationTime != null)
      groupInformation["creationTime"] = groupEntity.creationTime;

    await userCollection.doc(groupEntity.groupId).update(groupInformation);
  }
}
