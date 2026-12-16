import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/providers/session_provider.dart';
import 'package:expense_tracker/screens/auth/login_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.signedIn});

  /// What to show when someone is logged in (Can passes MainShell here).
  final Widget signedIn;

  @override
  Widget build(BuildContext context) {
    final status = context.watch<SessionProvider>().status;
    switch (status) {
      case SessionStatus.loading:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case SessionStatus.signedOut:
        return const LoginScreen();
      case SessionStatus.signedIn:
        return signedIn;
    }
  }
}
