import 'dart:async';

import 'package:expense_tracker/firebase_options.dart';
import 'package:expense_tracker/providers/appearance_provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/session_provider.dart';
import 'package:expense_tracker/screens/auth/auth_gate.dart';
import 'package:expense_tracker/screens/main_shell.dart';
import 'package:expense_tracker/services/auth_service.dart';
import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:expense_tracker/theme/app_theme.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(SpendWiseApp(auth: FirebaseAuthService()));
}

class SpendWiseApp extends StatefulWidget {
  const SpendWiseApp({super.key, required this.auth});

  final AuthService auth;

  @override
  State<SpendWiseApp> createState() => _SpendWiseAppState();
}

class _SpendWiseAppState extends State<SpendWiseApp> {
  final _expenses = ExpenseProvider();
  late final SessionProvider _session;

  @override
  void initState() {
    super.initState();
    _session = SessionProvider(widget.auth)..addListener(_syncAccount);
  }

  void _syncAccount() {
    final uid = _session.userId;
    if (uid == _expenses.userId && uid == CurrencyPreferences.userId) return;
    // Both clear the previous account synchronously, before their first await.
    unawaited(_expenses.setUser(uid));
    unawaited(CurrencyPreferences.setUser(uid));
  }

  @override
  void dispose() {
    _session.dispose();
    _expenses.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<AuthService>.value(value: widget.auth),
      ChangeNotifierProvider.value(value: _session),
      ChangeNotifierProvider.value(value: _expenses),
      ChangeNotifierProvider(create: (_) => AppearanceProvider()..load()),
    ],
    child: Consumer2<SessionProvider, AppearanceProvider>(
      builder: (context, session, appearance, _) => MaterialApp(
        // Discard the entire navigation stack, including dialogs and forms.
        key: ValueKey(session.userId),
        title: 'SpendWise',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: appearance.mode,
        home: const AuthGate(signedIn: MainShell()),
      ),
    ),
  );
}
