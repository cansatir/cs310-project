import 'dart:async';

import 'package:expense_tracker/providers/session_provider.dart';
import 'package:expense_tracker/screens/auth/auth_gate.dart';
import 'package:expense_tracker/screens/auth/auth_validators.dart';
import 'package:expense_tracker/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class FakeAuthService implements AuthService {
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthException? failWith;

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
    if (failWith != null) throw failWith!;
    emit(AuthUser(uid: 'u2', email: email, displayName: name));
  }

  @override
  Future<void> signOut() async => emit(null);
}

Widget _app(FakeAuthService fake) => MultiProvider(
  providers: [
    Provider<AuthService>.value(value: fake),
    ChangeNotifierProvider(create: (_) => SessionProvider(fake)),
  ],
  child: const MaterialApp(home: AuthGate(signedIn: Text('APP HOME'))),
);

void main() {
  group('AuthValidators', () {
    test('email must be filled and well formed', () {
      expect(AuthValidators.email(''), isNotNull);
      expect(AuthValidators.email('abc'), isNotNull);
      expect(AuthValidators.email('a@b.com'), isNull);
    });

    test('signup password needs at least 8 characters', () {
      expect(AuthValidators.signupPassword('1234567'), isNotNull);
      expect(AuthValidators.signupPassword('12345678'), isNull);
    });

    test('confirm password must match', () {
      expect(AuthValidators.confirmPassword('abc', 'abd'), isNotNull);
      expect(AuthValidators.confirmPassword('abc', 'abc'), isNull);
    });
  });

  group('Session flow', () {
    testWidgets('shows a spinner first, then login when signed out', (
      tester,
    ) async {
      final fake = FakeAuthService();
      await tester.pumpWidget(_app(fake));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      fake.emit(null);
      await tester.pump();
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('restores an existing session', (tester) async {
      final fake = FakeAuthService();
      await tester.pumpWidget(_app(fake));
      fake.emit(const AuthUser(uid: 'u1', email: 'a@b.com'));
      await tester.pump();
      expect(find.text('APP HOME'), findsOneWidget);
    });

    testWidgets('empty submit shows inline errors', (tester) async {
      final fake = FakeAuthService();
      await tester.pumpWidget(_app(fake));
      fake.emit(null);
      await tester.pump();

      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await tester.pump();
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
    });

    testWidgets('valid login opens the app', (tester) async {
      final fake = FakeAuthService();
      await tester.pumpWidget(_app(fake));
      fake.emit(null);
      await tester.pump();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'a@b.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'secret',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await tester.pumpAndSettle();

      expect(find.text('APP HOME'), findsOneWidget);
    });

    testWidgets('a failed login shows the error and stays on login', (
      tester,
    ) async {
      final fake = FakeAuthService()
        ..failWith = AuthException('Incorrect email or password.');
      await tester.pumpWidget(_app(fake));
      fake.emit(null);
      await tester.pump();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'a@b.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'wrongpass',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await tester.pumpAndSettle();

      expect(find.text('Incorrect email or password.'), findsOneWidget);
      expect(find.text('APP HOME'), findsNothing);
    });

    testWidgets('sign out returns to login', (tester) async {
      final fake = FakeAuthService();
      await tester.pumpWidget(_app(fake));
      fake.emit(const AuthUser(uid: 'u1'));
      await tester.pump();
      expect(find.text('APP HOME'), findsOneWidget);

      fake.emit(null);
      await tester.pump();
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('does not overflow on a small screen with keyboard', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.reset);

      final fake = FakeAuthService();
      await tester.pumpWidget(_app(fake));
      fake.emit(null);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
