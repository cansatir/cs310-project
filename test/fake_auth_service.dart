import 'dart:async';

import 'package:expense_tracker/services/auth_service.dart';

class FakeAuthService implements AuthService {
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthException? failWith;
  Object? signupFailure;
  Completer<void>? signupPending;
  bool emitSignupSession = true;
  final signupCalls = <List<String>>[];
  final passwordChangeUserIds = <String>[];

  void emit(AuthUser? user) => _controller.add(user);

  @override
  Stream<AuthUser?> authStateChanges() => _controller.stream;

  @override
  Future<void> signIn(String email, String password) async {
    if (failWith != null) throw failWith!;
    emit(AuthUser(uid: 'u1', email: email));
  }

  @override
  Future<void> signUp(String name, String email, String password) async {
    signupCalls.add([name, email, password]);
    if (signupPending != null) await signupPending!.future;
    if (signupFailure != null) throw signupFailure!;
    if (emitSignupSession) {
      emit(AuthUser(uid: 'u2', email: email, displayName: name));
    }
  }

  @override
  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    passwordChangeUserIds.add(userId);
    if (failWith != null) throw failWith!;
  }

  @override
  Future<void> signOut() async => emit(null);
}
