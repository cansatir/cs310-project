import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/setting_screen.dart';
import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class FailingCurrencyStore extends InMemorySharedPreferencesStore {
  FailingCurrencyStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.expense_currency.account-a') return false;
    return super.setValue(valueType, key, value);
  }
}

class TestExpenseProvider extends ExpenseProvider {
  @override
  String? userId = 'account-a';

  @override
  Future<void> load() async {
    isLoading = false;
    notifyListeners();
  }
}

Widget settingsApp(ExpenseProvider expenses) {
  return ChangeNotifierProvider.value(
    value: expenses,
    child: const MaterialApp(home: SettingScreen()),
  );
}

Finder currencyChip(String code) {
  return find.widgetWithText(ChoiceChip, code);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyPreferences.setUser(null);
  });

  test('currency defaults to USD and formats the unchanged amount', () async {
    expect(await CurrencyPreferences.load(), ExpenseCurrency.usd);
    expect(ExpenseCurrency.eur.format(10, locale: 'en_US'), '€10.00');
  });

  test('isolates accounts, restores preferences and rejects signed-out writes', () async {
    SharedPreferences.setMockInitialValues({'expense_currency': 'EUR'});
    await CurrencyPreferences.setUser('account-a');
    expect(CurrencyPreferences.current.value, ExpenseCurrency.usd);
    await CurrencyPreferences.save(ExpenseCurrency.tryLira);
    await CurrencyPreferences.setUser('account-b');
    expect(CurrencyPreferences.current.value, ExpenseCurrency.usd);
    await CurrencyPreferences.save(ExpenseCurrency.eur);
    await CurrencyPreferences.setUser(null);
    expect(CurrencyPreferences.status.value, CurrencyLoadStatus.signedOut);
    expect(CurrencyPreferences.current.value, ExpenseCurrency.usd);
    await expectLater(
      CurrencyPreferences.save(ExpenseCurrency.eur),
      throwsStateError,
    );
    await CurrencyPreferences.setUser('account-a');
    expect(CurrencyPreferences.current.value, ExpenseCurrency.tryLira);
    await CurrencyPreferences.setUser('account-b');
    expect(CurrencyPreferences.current.value, ExpenseCurrency.eur);
  });

  test('older reads cannot publish after switching accounts', () async {
    SharedPreferences.setMockInitialValues({
      'expense_currency.account-a': 'TRY',
      'expense_currency.account-b': 'EUR',
    });
    final first = CurrencyPreferences.setUser('account-a');
    final second = CurrencyPreferences.setUser('account-b');
    await Future.wait([first, second]);
    expect(CurrencyPreferences.current.value, ExpenseCurrency.eur);
  });

  testWidgets('allows retry after a failed currency restore', (tester) async {
    final expenses = TestExpenseProvider();
    await expenses.load();
    SharedPreferences.setMockInitialValues({
      'expense_currency.account-a': 'invalid',
    });
    await CurrencyPreferences.setUser(expenses.userId);
    await tester.pumpWidget(settingsApp(expenses));
    expect(find.text('Could not load currency. Retry'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('expense_currency.account-a', 'EUR');
    await tester.tap(find.text('Could not load currency. Retry'));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<ChoiceChip>(currencyChip('EUR')).selected, isTrue);
  });

  testWidgets('keeps currency locked when expense loading fails', (tester) async {
    final expenses = TestExpenseProvider()..errorMessage = 'Load failed';
    await expenses.load();
    await CurrencyPreferences.setUser(expenses.userId);
    await tester.pumpWidget(settingsApp(expenses));
    expect(currencyChip('EUR'), findsNothing);
    expect(
      find.text('Currency is locked until your expenses can be loaded.'),
      findsOneWidget,
    );
  });

  testWidgets('saves a currency and restores it in a fresh Settings screen', (
    tester,
  ) async {
    final expenses = ExpenseProvider();
    await expenses.setUser('settings-user');
    await CurrencyPreferences.setUser(expenses.userId);
    await tester.pumpWidget(settingsApp(expenses));
    await tester.pump();
    expect(tester.widget<ChoiceChip>(currencyChip('USD')).selected, isTrue);

    await tester.tap(currencyChip('TRY'));
    await tester.pump();
    await tester.pump();
    expect(CurrencyPreferences.current.value, ExpenseCurrency.tryLira);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(settingsApp(expenses));
    await tester.pump();
    expect(tester.widget<ChoiceChip>(currencyChip('TRY')).selected, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('expense_currency.settings-user'), 'TRY');
  });

  testWidgets('shows a save error and keeps the previous currency', (
    tester,
  ) async {
    final previousStore = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = FailingCurrencyStore();
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = previousStore;
    });

    final expenses = TestExpenseProvider();
    await expenses.load();
    await CurrencyPreferences.setUser(expenses.userId);
    await tester.pumpWidget(settingsApp(expenses));

    await tester.tap(currencyChip('EUR'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Could not save the currency. Try again.'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(currencyChip('USD')).selected, isTrue);
    expect(tester.widget<ChoiceChip>(currencyChip('EUR')).selected, isFalse);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('expense_currency.account-a'), isNull);
  });

  testWidgets('locks currency with an expense and unlocks when removed', (
    tester,
  ) async {
    final expenses = ExpenseProvider();
    await expenses.setUser('settings-user');
    await CurrencyPreferences.setUser(expenses.userId);
    final expense = Expense(
      title: 'Lunch',
      amount: 12,
      date: DateTime(2026, 11, 22),
      category: Category.Food,
    );
    await expenses.addExpense(expense);
    await tester.pumpWidget(settingsApp(expenses));
    await tester.pump();

    expect(tester.widget<ChoiceChip>(currencyChip('EUR')).onSelected, isNull);
    expect(find.textContaining('Currency is locked'), findsOneWidget);

    await expenses.removeExpense(expense);
    await tester.pump();
    expect(
      tester.widget<ChoiceChip>(currencyChip('EUR')).onSelected,
      isNotNull,
    );
  });

  test('bundles the local illustration and custom font', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final image = await rootBundle.load('assets/images/spendwise_mark.png');
    final font = await rootBundle.load('assets/fonts/RobotoMono-Medium.ttf');
    expect(image.lengthInBytes, greaterThan(0));
    expect(font.lengthInBytes, greaterThan(0));
  });

  for (final size in [const Size(320, 568), const Size(430, 932)]) {
    testWidgets('Settings fits $size and handles remote image failure', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final expenses = ExpenseProvider();
      await expenses.setUser('settings-user');
      await CurrencyPreferences.setUser(expenses.userId);
      await tester.pumpWidget(settingsApp(expenses));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final about = tester.widget<Text>(find.text('About'));
      expect(about.style?.fontFamily, 'RobotoMono');
      expect(
        find.bySemanticsLabel('Chart illustration unavailable'),
        findsOneWidget,
      );
    });
  }
}
