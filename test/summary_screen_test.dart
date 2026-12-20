import 'dart:async';

import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/summary_screen.dart';
import 'package:expense_tracker/services/local_expense_repository.dart';
import 'package:expense_tracker/services/summary_preferences.dart';
import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:expense_tracker/widgets/shared/money_text.dart';
import 'package:expense_tracker/widgets/shared/month_selector.dart';
import 'package:expense_tracker/widgets/shared/monthly_total_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SlowExpenseRepository extends LocalExpenseRepository {
  final pending = Completer<List<Expense>>();

  @override
  Future<List<Expense>> load(String userId) => pending.future;
}

class TestSummaryPreferences extends SummaryPreferences {
  final month = DateTime(2026, 12);
  bool failLoad = false;
  bool failSave = false;
  Completer<DateTime>? pendingLoad;
  int readCount = 0;
  int writeCount = 0;

  @override
  Future<DateTime> load(String userId) async {
    readCount++;
    if (failLoad) throw StateError('Read failed');
    if (userId == 'A' && pendingLoad != null) return pendingLoad!.future;
    return month;
  }

  @override
  Future<void> save(String userId, DateTime month) async {
    writeCount++;
    if (failSave) throw StateError('Write failed');
    await super.save(userId, month);
  }
}

void main() {
  final current = DateTime(2026, 12);
  final previous = DateTime(2026, 11);
  late ExpenseProvider provider;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> setupUser() async {
    provider = ExpenseProvider();
    addTearDown(provider.dispose);
    await provider.setUser('A');
    await CurrencyPreferences.setUser('A');
  }

  Future<void> openSummary(
    WidgetTester tester,
    SummaryPreferences preferences,
  ) => tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(home: SummaryScreen(preferences: preferences)),
    ),
  );

  DateTime displayedMonth(WidgetTester tester) =>
      tester.widget<MonthSelector>(find.byType(MonthSelector)).month;

  double displayedTotal(WidgetTester tester) =>
      tester.widget<MonthlyTotalCard>(find.byType(MonthlyTotalCard)).total;

  double categoryTotal(WidgetTester tester, Category category) {
    final row = find.ancestor(
      of: find.text(category.name),
      matching: find.byType(Wrap),
    );
    final money = find.descendant(of: row, matching: find.byType(MoneyText));
    return tester.widget<MoneyText>(money).amount;
  }

  Expense expense(
    String id,
    double amount,
    Category category,
    DateTime month,
  ) => Expense(
    id: id,
    title: id,
    amount: amount,
    date: DateTime(month.year, month.month, 5),
    category: category,
  );

  testWidgets('restores selection and isolates accounts and signed-out state', (
    tester,
  ) async {
    await setupUser();
    final preferences = SummaryPreferences(now: () => current);
    await preferences.save('B', DateTime(2025, 1));
    await provider.addExpense(expense('A-only', 40, Category.Food, previous));
    await openSummary(tester, preferences);
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), current);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), previous);
    expect(displayedTotal(tester), 40);

    await tester.pumpWidget(const SizedBox.shrink());
    await openSummary(tester, SummaryPreferences(now: () => current));
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), previous);
    expect(displayedTotal(tester), 40);

    await provider.setUser('B');
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), DateTime(2025, 1));
    expect(displayedTotal(tester), 0);
    await provider.setUser(null);
    await tester.pumpAndSettle();
    expect(find.text('Sign in to view your summary.'), findsOneWidget);
    expect(find.byType(MonthSelector), findsNothing);
    expect(find.byType(MonthlyTotalCard), findsNothing);

    await provider.setUser('A');
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), previous);
    expect(displayedTotal(tester), 40);
  });

  testWidgets('monthly and category totals follow provider CRUD', (
    tester,
  ) async {
    await setupUser();
    await openSummary(tester, SummaryPreferences(now: () => current));
    await tester.pumpAndSettle();
    expect(displayedTotal(tester), 0);
    expect(find.text('No expenses recorded for this month.'), findsOneWidget);

    final lunch = expense('lunch', 20, Category.Food, current);
    await provider.addExpense(lunch);
    await provider.addExpense(expense('bus', 15, Category.Transport, current));
    await provider.addExpense(expense('old', 100, Category.Food, previous));
    await tester.pumpAndSettle();
    expect(displayedTotal(tester), 35);
    expect(categoryTotal(tester, Category.Food), 20);
    expect(categoryTotal(tester, Category.Transport), 15);

    await provider.updateExpense(
      expense('lunch', 30, Category.Transport, current),
    );
    await tester.pumpAndSettle();
    expect(displayedTotal(tester), 45);
    expect(categoryTotal(tester, Category.Food), 0);
    expect(categoryTotal(tester, Category.Transport), 45);

    final moved = expense('lunch', 30, Category.Transport, previous);
    await provider.updateExpense(moved);
    await tester.pumpAndSettle();
    expect(displayedTotal(tester), 15);
    await provider.removeExpense(
      provider.expenses.firstWhere((e) => e.id == 'bus'),
    );
    await tester.pumpAndSettle();
    expect(displayedTotal(tester), 0);
    expect(find.text('No expenses recorded for this month.'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(displayedTotal(tester), 130);
  });

  testWidgets('provider loading is not shown as an empty month', (
    tester,
  ) async {
    final repository = SlowExpenseRepository();
    provider = ExpenseProvider(repository: repository);
    addTearDown(provider.dispose);
    final loading = provider.setUser('A');
    final preferences = TestSummaryPreferences();
    await openSummary(tester, preferences);
    await tester.pump();

    expect(provider.isLoading, isTrue);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(MonthlyTotalCard), findsNothing);
    expect(find.text('No expenses recorded for this month.'), findsNothing);

    repository.pending.complete([]);
    await loading;
    await tester.pumpAndSettle();
    expect(displayedTotal(tester), 0);
    expect(find.text('No expenses recorded for this month.'), findsOneWidget);
  });

  testWidgets('expense load error is not an empty month and retry works', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = LocalExpenseRepository.storageKeyFor('A');
    await prefs.setString(key, 'invalid JSON');
    await setupUser();
    await openSummary(tester, SummaryPreferences(now: () => current));
    await tester.pumpAndSettle();

    expect(find.text(provider.errorMessage!), findsOneWidget);
    expect(find.text('No expenses recorded for this month.'), findsNothing);
    expect(find.byType(MonthlyTotalCard), findsNothing);
    await prefs.setString(key, '[]');
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(provider.errorMessage, isNull);
    expect(displayedTotal(tester), 0);
    expect(find.text('No expenses recorded for this month.'), findsOneWidget);
  });

  testWidgets('preference read/write errors are visible and can retry', (
    tester,
  ) async {
    await setupUser();
    final preferences = TestSummaryPreferences()..failLoad = true;
    await openSummary(tester, preferences);
    await tester.pumpAndSettle();
    expect(find.text('Could not load the selected month.'), findsOneWidget);
    expect(find.byType(MonthlyTotalCard), findsNothing);

    preferences.failLoad = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), current);
    preferences.failSave = true;
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), current);
    expect(
      find.text('Could not save the selected month. Please try again.'),
      findsOneWidget,
    );

    preferences.failSave = false;
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), previous);
    expect(await SummaryPreferences().load('A'), previous);
    expect(find.textContaining('Could not save'), findsNothing);
  });

  testWidgets('late result from a previous account cannot replace the month', (
    tester,
  ) async {
    await setupUser();
    final load = Completer<DateTime>();
    final preferences = TestSummaryPreferences()..pendingLoad = load;
    await openSummary(tester, preferences);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(MonthSelector), findsNothing);

    await provider.setUser('B');
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), current);
    load.complete(DateTime(2024, 4));
    await tester.pumpAndSettle();
    expect(displayedMonth(tester), current);
    expect(tester.takeException(), isNull);

    await provider.setUser(null);
    await tester.pumpAndSettle();
    expect(preferences.readCount, 2);
    expect(preferences.writeCount, 0);
    expect(find.byType(MonthSelector), findsNothing);
  });
}
