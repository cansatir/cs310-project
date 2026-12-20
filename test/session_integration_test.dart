import 'dart:async';

import 'package:expense_tracker/main.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/main_shell.dart';
import 'package:expense_tracker/services/auth_service.dart';
import 'package:expense_tracker/services/expense_repository.dart';
import 'package:expense_tracker/services/local_expense_repository.dart';
import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:expense_tracker/widgets/new_expense.dart';
import 'package:expense_tracker/widgets/shared/monthly_total_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_auth_service.dart';

class _DelayedDelete extends LocalExpenseRepository {
  final pending = Completer<List<Expense>>();

  @override
  Future<List<Expense>> removeExpense(String userId, String expenseId) =>
      pending.future;
}

Expense _record() => Expense(
  title: 'Train ticket',
  amount: 25,
  category: Category.Transport,
  date: DateTime.now(),
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyPreferences.setUser(null);
  });

  testWidgets(
    'restored session, account switch and logout clear protected routes',
    (tester) async {
      final auth = FakeAuthService();
      await LocalExpenseRepository().addExpense('A', _record());
      await CurrencyPreferences.setUser('A');
      await CurrencyPreferences.save(ExpenseCurrency.eur);
      await CurrencyPreferences.setUser(null);
      await tester.pumpWidget(SpendWiseApp(auth: auth));
      auth.emit(const AuthUser(uid: 'A'));
      await tester.pumpAndSettle();
      expect(find.text('Train ticket'), findsOneWidget);
      expect(CurrencyPreferences.current.value, ExpenseCurrency.eur);
      await tester.tap(find.text('Add expense'));
      await tester.pumpAndSettle();
      expect(find.byType(NewExpense), findsOneWidget);

      auth.emit(const AuthUser(uid: 'B'));
      await tester.pumpAndSettle();
      expect(find.byType(NewExpense), findsNothing);
      expect(find.text('Train ticket'), findsNothing);
      expect(CurrencyPreferences.current.value, ExpenseCurrency.usd);
      expect(
        find.text('No expenses yet. Add your first expense.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(CurrencyPreferences.userId, isNull);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.byType(MainShell, skipOffstage: false), findsNothing);
      expect(
        Navigator.of(tester.element(find.text('Welcome back'))).canPop(),
        isFalse,
      );
      auth.emit(const AuthUser(uid: 'A'));
      await tester.pumpAndSettle();
      expect(find.text('Train ticket'), findsOneWidget);
      expect(CurrencyPreferences.current.value, ExpenseCurrency.eur);
    },
  );

  testWidgets('Account changes the password without resetting expenses', (
    tester,
  ) async {
    final auth = FakeAuthService();
    await LocalExpenseRepository().addExpense('A', _record());
    await tester.pumpWidget(SpendWiseApp(auth: auth));
    auth.emit(
      const AuthUser(
        uid: 'A',
        email: 'user@example.test',
        displayName: 'Test User',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Test User'), findsOneWidget);
    expect(find.text('user@example.test'), findsOneWidget);
    await tester.tap(find.text('Change password'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    final submit = find.text('Save password');
    await tester.enterText(fields.at(0), 'incorrect-old-password');
    await tester.enterText(fields.at(1), 'new-password-example');
    await tester.enterText(fields.at(2), 'mismatch-password');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(auth.passwordChangeUserIds, isEmpty);

    await tester.enterText(fields.at(2), 'new-password-example');
    auth.failWith = AuthException('Incorrect email or password.');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Incorrect email or password.'), findsOneWidget);

    auth.failWith = null;
    await tester.enterText(fields.at(0), 'current-password-example');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(auth.passwordChangeUserIds, ['A', 'A']);
    expect(find.text('Password changed.'), findsOneWidget);
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Train ticket'), findsOneWidget);
  });

  testWidgets('a bad read shows Retry on both tabs, never an empty account', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('expenses.A', 'invalid');
    final auth = FakeAuthService();
    await tester.pumpWidget(SpendWiseApp(auth: auth));
    auth.emit(const AuthUser(uid: 'A'));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    await prefs.setString('expenses.A', '[]');
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No expenses recorded for this month.'), findsOneWidget);
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsOneWidget);
  });

  for (final swipe in [true, false]) {
    testWidgets('delayed failed deletion keeps the card (swipe: $swipe)', (
      tester,
    ) async {
      final repo = _DelayedDelete();
      final record = _record();
      await repo.addExpense('A', record);
      final provider = ExpenseProvider(repository: repo);
      addTearDown(provider.dispose);
      await CurrencyPreferences.setUser('A');
      await provider.setUser('A');
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: MainShell()),
        ),
      );
      await tester.pumpAndSettle();
      if (swipe) {
        await tester.drag(
          find.byKey(ValueKey(record.id)),
          const Offset(-600, 0),
        );
      } else {
        await tester.tap(find.byTooltip('Actions for Train ticket'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Expense deleted'), findsNothing);
      expect(provider.expenses.single.id, record.id);
      repo.pending.completeError(const ExpenseDataException('Write failed'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not delete expense. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Train ticket'), findsOneWidget);
      expect(find.text('Expense deleted'), findsNothing);

      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      final card = tester.widget<MonthlyTotalCard>(
        find.byType(MonthlyTotalCard),
      );
      expect(card.total, record.amount);
      expect(tester.takeException(), isNull);
    });
  }
}
