import 'dart:math' as math;

import 'package:bloc/bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:self_host_group_chat_app/features/data/auth/account_link_service.dart';
import 'package:self_host_group_chat_app/features/data/notifications/egymt_notification_service.dart';
import 'package:self_host_group_chat_app/features/data/auth/google_auth_gateway.dart';
import 'package:self_host_group_chat_app/features/data/remote/models/user_model.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/get_current_uid_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/is_sign_in_usecase.dart';
import 'package:self_host_group_chat_app/features/domain/use_cases/sign_out_usecase.dart';
part 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  final IsSignInUseCase isSignInUseCase;
  final SignOutUseCase signOutUseCase;
  final GetCurrentUIDUseCase getCurrentUIDUseCase;
  final AccountLinkService _linkService;
  final GoogleAuthGateway googleGateway;

  AuthCubit({
    required this.isSignInUseCase,
    required this.signOutUseCase,
    required this.getCurrentUIDUseCase,
    AccountLinkService? accountLinkService,
    GoogleAuthGateway? googleGateway,
  })  : _linkService = accountLinkService ?? AccountLinkService(),
        googleGateway = googleGateway ?? GoogleAuthGatewayFactory.create(),
        super(AuthInitial());

  bool get isGuest => _linkService.isGuest;

  Future<void> appStarted() async {
    try {
      final auth = FirebaseAuth.instance;

      // Firebase Auth restores its persisted user locally. Emit the signed-in
      // state immediately so the app can open without waiting for Firestore.
      // Profile repair is background work and may complete after reconnecting.
      final cachedUser = auth.currentUser;
      if (cachedUser != null) {
        emit(Authenticated(uid: cachedUser.uid));
        _ensureProfile(cachedUser.uid, email: cachedUser.email).catchError(
          (Object error) {
            print('Offline profile sync deferred: $error');
          },
        );
        return;
      }

      User? user = await auth.authStateChanges().first;
      if (user == null) {
        final credential = await auth.signInAnonymously();
        user = credential.user;
      }
      if (user == null) {
        emit(UnAuthenticated(reason: 'No user returned by Firebase Auth'));
        return;
      }

      // Authentication succeeded; do not hold the first screen on Firestore.
      emit(Authenticated(uid: user.uid));
      _ensureProfile(user.uid, email: user.email).catchError((Object error) {
        print('Profile sync deferred until connection is available: $error');
      });
    } on FirebaseAuthException catch (error) {
      print("Firebase Auth failed [${error.code}]: ${error.message}");
      emit(UnAuthenticated(reason: 'Firebase Auth: ${error.code}'));
    } on FirebaseException catch (error) {
      print("Firebase service failed [${error.code}]: ${error.message}");
      emit(UnAuthenticated(reason: '${error.plugin}: ${error.code}'));
    } catch (error) {
      print("Startup failed: $error");
      emit(UnAuthenticated(reason: error.runtimeType.toString()));
    }
  }

  Future<void> continueAsGuest() => appStarted();

  Future<void> signInWithEmail({required String email, required String password}) async {
    final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) throw StateError('Firebase returned no signed-in user');
    await _ensureProfile(user.uid, email: user.email);
    emit(Authenticated(uid: user.uid));
  }

  Future<void> createEmailAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    final credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) throw StateError('Firebase returned no created user');
    await _ensureProfile(user.uid, email: user.email, name: name);
    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
      'name': name,
      'email': email.trim(),
      'uid': user.uid,
    }, SetOptions(merge: true));
    emit(Authenticated(uid: user.uid));
  }

  /// Signs in with Google from the access screen (nobody is signed in there).
  Future<void> signInWithGoogle() async {
    final user = await googleGateway.signIn();
    await _ensureProfile(user.uid, email: user.email, name: user.displayName);
    emit(Authenticated(uid: user.uid));
  }

  /// Links the current guest to Google. Same UID, so profile, chats and groups stay.
  Future<void> linkWithGoogle() async {
    await googleGateway.linkCurrentAccount();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final email = user.email ?? '';
    if (email.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'email': email});
    } catch (error) {
      print('Linked to Google, but profile email was not saved: $error');
    }
  }

  Future<void> sendPasswordReset(String email) async {
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> linkWithEmail({required String email, required String password}) async {
    final user = await _linkService.linkWithEmail(email: email, password: password);
    try {
      await FirebaseFirestore.instance.collection("users").doc(user.uid)
          .update({"email": email.trim()});
    } catch (error) {
      print("Linked, but profile email was not saved: $error");
    }
  }

  /// Ends a guest session and opens the existing-account access screen.
  /// The guest UID and its data are not merged into the account that signs in next.
  Future<void> switchToExistingAccount() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) await EgymtNotificationService.unregisterForUser(uid);
    emit(AuthInitial());
    await signOutUseCase.call();
    emit(AuthSignedOut());
  }

  /// A guest sign-out starts a fresh guest session; a permanent account sign-out
  /// opens the access screen instead of silently creating another guest.
  Future<void> signOut() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) await EgymtNotificationService.unregisterForUser(uid);
    final wasGuest = FirebaseAuth.instance.currentUser?.isAnonymous ?? false;
    emit(AuthInitial());
    try {
      await signOutUseCase.call();
      if (wasGuest) {
        await appStarted();
      } else {
        emit(AuthSignedOut());
      }
    } catch (error) {
      emit(UnAuthenticated(reason: 'Sign out failed'));
      rethrow;
    }
  }

  Future<void> _ensureProfile(String uid, {String? email, String? name}) async {
    final profileRef = FirebaseFirestore.instance.collection("users").doc(uid);
    final snapshot = await profileRef.get();
    if (snapshot.exists) {
      // Repair older profiles that were created before local avatars existed.
      // The transaction writes an avatar only if it is still missing, so
      // subsequent launches never randomize a user's saved selection.
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final latest = await transaction.get(profileRef);
        final savedAvatar = latest.data()?["avatarIndex"];
        if (savedAvatar is int && savedAvatar >= 1 && savedAvatar <= 12) return;
        if (!latest.exists) return;
        transaction.set(profileRef, {
          "avatarIndex": math.Random.secure().nextInt(12) + 1,
        }, SetOptions(merge: true));
      });
      if (email != null && email.isNotEmpty) {
        await profileRef.set({"email": email}, SetOptions(merge: true));
      }
      await _ensurePublicId(profileRef);
      return;
    }

    final shortId = uid.length >= 4 ? uid.substring(0, 4) : uid;
    final profile = UserModel(
      name: (name == null || name.trim().isEmpty) ? "Guest $shortId" : name.trim(),
      email: email ?? "",
      uid: uid,
      isOnline: true,
      status: "",
      dob: "",
      gender: "",
      avatarIndex: math.Random.secure().nextInt(12) + 1,
    ).toDocument();
    await profileRef.set(profile);
    await _ensurePublicId(profileRef);
  }

  /// Assigns a persistent eight-digit public ID. A query checks for an existing
  /// collision before a transaction writes the ID to this user's own profile.
  Future<void> _ensurePublicId(
    DocumentReference<Map<String, dynamic>> profileRef,
  ) async {
    final users = FirebaseFirestore.instance.collection("users");

    for (var attempt = 0; attempt < 12; attempt++) {
      final current = await profileRef.get();
      final existing = current.data()?["publicId"];
      if (existing is String && existing.length == 8 && int.tryParse(existing) != null) {
        return;
      }

      final candidate = (10000000 + math.Random.secure().nextInt(90000000)).toString();
      final matches = await users
          .where("publicId", isEqualTo: candidate)
          .limit(1)
          .get();
      if (matches.docs.any((doc) => doc.id != profileRef.id)) {
        continue;
      }

      final assigned = await FirebaseFirestore.instance.runTransaction<bool>((transaction) async {
        final latest = await transaction.get(profileRef);
        final latestId = latest.data()?["publicId"];
        if (latestId is String && latestId.length == 8 && int.tryParse(latestId) != null) {
          return true;
        }
        if (!latest.exists) return false;
        transaction.update(profileRef, {"publicId": candidate});
        return true;
      });

      if (assigned) return;
    }

    throw StateError("Could not allocate a unique eight-digit public ID");
  }
}
