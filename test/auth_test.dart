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
  Object? signupFailure;
  Completer<void>? signupPending;
  bool emitSignupSession = true;
  final signupCalls = <List<String>>[];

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
  Future<void> signOut() async => emit(null);
}

Widget _app(FakeAuthService fake, {double textScale = 1}) => MultiProvider(
  providers: [
    Provider<AuthService>.value(value: fake),
    ChangeNotifierProvider(create: (_) => SessionProvider(fake)),
  ],
  child: MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: const AuthGate(signedIn: Text('APP HOME')),
  ),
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

  Future<void> openSignup(WidgetTester tester, FakeAuthService fake) async {
    await tester.pumpWidget(_app(fake));
    fake.emit(null);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't have an account? Sign up"));
    await tester.pumpAndSettle();
  }

  Future<void> fillSignup(WidgetTester tester) async {
    final values = [
      '  Demo Student  ',
      '  demo@example.com  ',
      'password123',
      'password123',
    ];
    for (var i = 0; i < values.length; i++) {
      await tester.enterText(find.byType(TextFormField).at(i), values[i]);
    }
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign up'));
  }

  group('Signup flow', () {
    testWidgets('invalid input never calls the registration service', (
      tester,
    ) async {
      final fake = FakeAuthService();
      await openSignup(tester, fake);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
      await tester.pumpAndSettle();
      expect(find.text('Name is required'), findsOneWidget);
      expect(fake.signupCalls, isEmpty);
      expect(find.text('APP HOME'), findsNothing);
    });

    testWidgets(
      'registers through AuthService and reveals AuthGate without an auth back route',
      (tester) async {
        final fake = FakeAuthService();
        await openSignup(tester, fake);
        await fillSignup(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
        await tester.pumpAndSettle();
        expect(fake.signupCalls, [
          ['Demo Student', 'demo@example.com', 'password123'],
        ]);
        expect(find.text('APP HOME'), findsOneWidget);
        expect(find.text('Create account'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('APP HOME'), findsOneWidget);
        fake.emit(null);
        await tester.pumpAndSettle();
        expect(find.text('Welcome back'), findsOneWidget);
      },
    );

    testWidgets(
      'does not open the app before the auth stream confirms a session',
      (tester) async {
        final fake = FakeAuthService()..emitSignupSession = false;
        await openSignup(tester, fake);
        await fillSignup(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
        await tester.pumpAndSettle();
        expect(find.text('APP HOME'), findsNothing);
        fake.emit(const AuthUser(uid: 'u2'));
        await tester.pumpAndSettle();
        expect(find.text('APP HOME'), findsOneWidget);
      },
    );

    testWidgets(
      'waits for registration and ignores keyboard double submission',
      (tester) async {
        final pending = Completer<void>();
        final fake = FakeAuthService()..signupPending = pending;
        await openSignup(tester, fake);
        await fillSignup(tester);
        final keyboardSubmit = tester
            .widget<TextField>(find.byType(TextField).last)
            .onSubmitted!;
        await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
        await tester.pump();
        keyboardSubmit('password123');
        await tester.pump();
        expect(fake.signupCalls, hasLength(1));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(find.text('APP HOME'), findsNothing);
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.text('APP HOME'), findsOneWidget);
      },
    );

    for (final message in [
      'An account already exists for this email.',
      'Password is too weak. Use at least 8 characters.',
      'No internet connection. Check your network and try again.',
    ]) {
      testWidgets(
        'registration error preserves inputs and allows retry: $message',
        (tester) async {
          final fake = FakeAuthService()
            ..signupFailure = AuthException(message);
          await openSignup(tester, fake);
          await fillSignup(tester);
          await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
          await tester.pumpAndSettle();
          expect(find.text(message), findsOneWidget);
          expect(find.text('APP HOME'), findsNothing);
          expect(
            tester
                .widget<TextFormField>(find.byType(TextFormField).at(1))
                .controller!
                .text,
            '  demo@example.com  ',
          );
          fake.signupFailure = null;
          await tester.ensureVisible(
            find.widgetWithText(FilledButton, 'Sign up'),
          );
          await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
          await tester.pumpAndSettle();
          expect(fake.signupCalls, hasLength(2));
          expect(find.text('APP HOME'), findsOneWidget);
        },
      );
    }

    testWidgets(
      'signup error and retry fit a small screen with large text and keyboard',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        addTearDown(tester.view.reset);
        final fake = FakeAuthService()
          ..signupFailure = AuthException(
            'No internet connection. Check your network and try again.',
          );
        await tester.pumpWidget(_app(fake, textScale: 1.3));
        fake.emit(null);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text("Don't have an account? Sign up"));
        await tester.tap(find.text("Don't have an account? Sign up"));
        await tester.pumpAndSettle();
        await fillSignup(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'No internet connection. Check your network and try again.',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Sign up'),
        );
        fake.signupFailure = null;
        await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
        await tester.pumpAndSettle();
        expect(find.text('APP HOME'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('unexpected errors show a safe message', (tester) async {
      final fake = FakeAuthService()
        ..signupFailure = StateError('private detail');
      await openSignup(tester, fake);
      await fillSignup(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
      await tester.pumpAndSettle();
      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('private detail'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'completion after leaving signup does not pop a different route',
      (tester) async {
        final pending = Completer<void>();
        final fake = FakeAuthService()..signupPending = pending;
        await openSignup(tester, fake);
        await fillSignup(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Welcome back'), findsOneWidget);
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.text('APP HOME'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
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
