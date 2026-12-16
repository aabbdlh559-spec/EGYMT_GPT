import 'package:equatable/equatable.dart';

class UserEntity extends Equatable {
  /// Older code stored this English sentence as the default status.
  static const String legacyDefaultStatus = "Hello there i'm using this app";

  /// The status to show or edit: empty when it is only the old English default,
  /// so the screen can show a default in the user's language instead.
  String get customStatus => status == legacyDefaultStatus ? '' : status;

  final String name;
  final String email;
  final String phoneNumber;
  final bool isOnline;
  final String uid;
  final String status;
  final String profileUrl;
  /// Index of the local anime avatar (1..12). Null means use the safe default.
  final int? avatarIndex;
  final String password;
  final String dob;
  final String gender;
  final String publicId;

  /// Whether the user appears in name-based user discovery. Searching by the
  /// exact user ID is not affected by this setting.
  final bool discoverable;

  UserEntity({
    this.name="",
    this.email="",
    this.phoneNumber="",
    this.isOnline = false,
    this.uid="",
    this.status = "Hello there i'm using this app",
    this.profileUrl="",
    this.avatarIndex,
    this.password="",
    this.dob="",
    this.gender="",
    this.publicId="",
    this.discoverable = true,
  });

  @override
  // TODO: implement props
  List<Object?> get props => [
    name,
    email,
    phoneNumber,
    isOnline,
    uid,
    status,
    profileUrl,
    avatarIndex,
    password,
    dob,
    gender,
    publicId,
    discoverable,
  ];
}
