import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

class UserModel extends UserEntity {
  UserModel({
    String name = "username",
    String email = "",
    String phoneNumber= "",
    bool isOnline= false,
    String uid= "",
    String status = "",
    String profileUrl = "",
    String dob= "",
    String gender= "",
    String publicId = "",
    bool discoverable = true,
  }) : super(
          name: name,
          email: email,
          phoneNumber: phoneNumber,
          isOnline: isOnline,
          uid: uid,
          status: status,
          profileUrl: profileUrl,
          gender: gender,
          dob:dob,
          publicId: publicId,
          discoverable: discoverable,
        );

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      name: json['name'],
      email: json['email'],
      phoneNumber: json['phoneNumber'],
      isOnline: json['isOnline'],
      uid: json['uid'],
      status: json['status'],
      profileUrl: json['profileUrl'],
      publicId: json['publicId'] is String ? json['publicId'] : '',

    );
  }

  factory UserModel.fromSnapshot(DocumentSnapshot snapshot) {
    final data = (snapshot.data() as Map<String, dynamic>?) ?? <String, dynamic>{};
    return UserModel(
      name: _text(data, 'name', 'username'),
      email: _text(data, 'email'),
      phoneNumber: _text(data, 'phoneNumber'),
      isOnline: data['isOnline'] == true,
      uid: _text(data, 'uid', snapshot.id),
      status: _text(data, 'status'),
      profileUrl: _text(data, 'profileUrl'),
      dob: _text(data, 'dob'),
      gender: _text(data, 'gender'),
      publicId: _text(data, 'publicId'),
      // Missing means "allowed": existing users keep appearing as before.
      discoverable: data['discoverable'] != false,
    );
  }

  static String _text(Map<String, dynamic> data, String key, [String fallback = ""]) {
    final value = data[key];
    return value is String ? value : fallback;
  }

  Map<String, dynamic> toDocument() {
    return {
      "name": name,
      "email": email,
      "phoneNumber": phoneNumber,
      "isOnline": isOnline,
      "uid": uid,
      "status": status,
      "profileUrl": profileUrl,
      "dob": dob,
      "gender": gender,
      "publicId": publicId,
      // `discoverable` is deliberately not written here: this document is used to
      // update existing profiles, and must never reset a privacy choice. The field
      // is written only when the user changes the setting.
    };
  }
}
