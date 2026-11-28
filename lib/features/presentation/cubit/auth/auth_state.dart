part of 'auth_cubit.dart';

abstract class AuthState extends Equatable {
  const AuthState();
}

class AuthInitial extends AuthState {
  @override
  List<Object> get props => [];
}

class Authenticated extends AuthState {
  final String uid;
  Authenticated({required this.uid});
  @override
  List<Object> get props => [uid];
}

class AuthSignedOut extends AuthState {
  @override
  List<Object> get props => [];
}

class UnAuthenticated extends AuthState {
  final String reason;
  const UnAuthenticated({this.reason = 'unknown'});
  @override
  List<Object> get props => [reason];
}
