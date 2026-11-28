import 'package:flutter_test/flutter_test.dart';
import 'package:self_host_group_chat_app/features/data/users/user_search.dart';
import 'package:self_host_group_chat_app/features/domain/entities/user_entity.dart';

void main() {
  final users = [
    UserEntity(uid: '1', name: 'Ahmed Ali', publicId: '12345678', status: 'Busy'),
    UserEntity(uid: '2', name: 'سارة', publicId: '87654321', status: 'Available'),
    UserEntity(uid: '3', name: 'Omar', publicId: '11112222', status: ''),
  ];

  test('empty query returns everyone', () {
    expect(UserSearch.filter(users, '  ').length, 3);
  });

  test('matches inside the name, ignoring case', () {
    expect(UserSearch.filter(users, 'ALI').map((u) => u.uid), ['1']);
  });

  test('matches Arabic names', () {
    expect(UserSearch.filter(users, 'سار').map((u) => u.uid), ['2']);
  });

  test('matches the 8-digit public ID and the status', () {
    expect(UserSearch.filter(users, '8765').map((u) => u.uid), ['2']);
    expect(UserSearch.filter(users, 'busy').map((u) => u.uid), ['1']);
  });

  test('the old English default status counts as no custom status', () {
    final legacy = UserEntity(uid: '4', name: 'X');
    expect(legacy.customStatus, '');
    expect(UserEntity(uid: '5', status: 'Working').customStatus, 'Working');
  });
}
