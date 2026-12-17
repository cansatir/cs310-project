import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:expense_tracker/services/auth_service.dart';

enum SessionStatus { loading, signedOut, signedIn }

class SessionProvider extends ChangeNotifier {
  SessionProvider(this._authService) {
    _subscription = _authService.authStateChanges().listen(
      _onUserChanged,
      onError: (_) => _onUserChanged(null),
    );
  }

  final AuthService _authService;
  late final StreamSubscription<AuthUser?> _subscription;

  SessionStatus _status = SessionStatus.loading;
  AuthUser? _user;

  SessionStatus get status => _status;
  AuthUser? get user => _user;
  String? get userId => _user?.uid;

  void _onUserChanged(AuthUser? user) {
    _user = user;
    _status = user == null ? SessionStatus.signedOut : SessionStatus.signedIn;
    notifyListeners();
  }

  Future<void> signOut() => _authService.signOut();

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
