import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';
import 'package:self_host_group_chat_app/features/domain/repositories/firebase_repository.dart';

/// Live profile of one user. There is intentionally no "get all users" use case.
class GetUserUseCase {
  final FirebaseRepository repository;

  GetUserUseCase({required this.repository});

  Stream<UserEntity?> call(String uid) {
    return repository.getUser(uid);
  }
}
