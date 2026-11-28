
import 'package:self_host_group_chat_app/features/domain/entities/engage_user_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/group_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/my_chat_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/text_messsage_entity.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

abstract class FirebaseRemoteDataSource {
  Future<void> verifyPhoneNumber(String phoneNumber);

  Future<void> getCreateCurrentUser(UserEntity user);
  Future<void> getCreateGroup(GroupEntity groupEntity);
  Future<void> joinGroup(GroupEntity groupEntity);
  Future<void> updateGroup(GroupEntity groupEntity);

  Future<void> signInWithPhoneNumber(String pinCode);

  Future<void> forgotPassword(String email);

  Future<void> signIn(UserEntity user);

  Future<void> signUp(UserEntity user);

  Future<void> getUpdateUser(UserEntity user);


  Future<bool> isSignIn();

  Future<void> signOut();

  Future<String> getCurrentUId();

  /// Live profile of ONE user (the signed-in user). The app never loads the
  /// whole users collection; other people are reached through friends/search.
  Stream<UserEntity?> getUser(String uid);

  Future<String> createOneToOneChatChannel(EngageUserEntity engageUserEntity);

  Future<String> getChannelId(EngageUserEntity engageUserEntity);

  Future<void> sendTextMessage(
      TextMessageEntity textMessageEntity, String channelId);
  Future<void> editGroupMessage(String channelId, String messageId, String content);
  Future<void> deleteGroupMessage(String channelId, String messageId);

  Stream<List<TextMessageEntity>> getMessages(String channelId);

  Future<void> addToMyChat(MyChatEntity myChatEntity);

  Future<void> createNewGroup(
      MyChatEntity myChatEntity, List<String> selectUserList);

  Stream<List<MyChatEntity>> getMyChat(String uid);
}
