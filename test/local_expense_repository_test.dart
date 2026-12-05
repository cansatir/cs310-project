import 'dart:convert';

import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/services/expense_repository.dart';
import 'package:expense_tracker/services/local_expense_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Expense record(String id, {double amount = 12}) => Expense(
  id: id,
  title: 'Lunch',
  amount: amount,
  date: DateTime(2026, 12, 5),
  category: Category.Food,
);

// Mimics SharedPreferences' cache changing before the platform confirms a write.
class ControlledPreferences implements SharedPreferences {
  final disk = <String, Object>{};
  final cache = <String, Object>{};
  bool returnFalse = false;
  bool throwOnWrite = false;
  bool throwOnRead = false;

  @override
  Future<void> reload() async {
    if (throwOnRead) throw StateError('Read failed');
    cache
      ..clear()
      ..addAll(disk);
  }

  @override
  String? getString(String key) => cache[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    cache[key] = value;
    if (throwOnWrite) throw StateError('Write failed');
    if (returnFalse) return false;
    disk[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'CRUD survives fresh repositories and isolates A/B/global data',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final legacy = jsonEncode([record('legacy').toJson()]);
      await prefs.setString('expenses', legacy);
      final repo = LocalExpenseRepository();
      expect(await repo.load('A'), isEmpty);
      await repo.addExpense('A', record('a'));
      await repo.addExpense('B', record('b'));
      await repo.updateExpense('A', record('a', amount: 25));
      final reopened = LocalExpenseRepository();
      expect((await reopened.load('A')).single.amount, 25);
      expect((await reopened.load('B')).single.id, 'b');
      await reopened.removeExpense('A', 'a');
      expect(await LocalExpenseRepository().load('A'), isEmpty);
      expect((await LocalExpenseRepository().load('B')).single.id, 'b');
      expect(prefs.getString('expenses'), legacy);
    },
  );

  test(
    'serializes rapid CRUD and continues after a rejected mutation',
    () async {
      final repo = LocalExpenseRepository();
      await Future.wait([
        repo.addExpense('A', record('a')),
        repo.addExpense('A', record('b')),
        repo.updateExpense('A', record('a', amount: 30)),
        repo.removeExpense('A', 'b'),
      ]);
      expect((await repo.load('A')).single.amount, 30);
      await expectLater(
        repo.addExpense('A', record('a')),
        throwsA(isA<ExpenseDataException>()),
      );
      await repo.addExpense('A', record('c'));
      expect((await repo.load('A')).map((e) => e.id), ['a', 'c']);
      await expectLater(
        repo.updateExpense('A', record('missing')),
        throwsA(isA<ExpenseDataException>()),
      );
      await expectLater(
        repo.removeExpense('A', 'missing'),
        throwsA(isA<ExpenseDataException>()),
      );
      expect(await LocalExpenseRepository().load('A'), hasLength(2));
    },
  );

  final malformed = [
    'not json',
    'null',
    '{}',
    '[null]',
    '[1]',
    '[{}]',
    jsonEncode([record('a').toJson()..remove('id')]),
    jsonEncode([record('a').toJson(), record('a').toJson()]),
  ];
  for (var i = 0; i < malformed.length; i++) {
    test('corrupt data case $i is reported without overwriting it', () async {
      final key = LocalExpenseRepository.storageKeyFor('A');
      SharedPreferences.setMockInitialValues({key: malformed[i]});
      final repo = LocalExpenseRepository();
      await expectLater(repo.load('A'), throwsA(isA<ExpenseDataException>()));
      await expectLater(
        repo.addExpense('A', record('new')),
        throwsA(isA<ExpenseDataException>()),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(key), malformed[i]);
    });
  }

  test('invalid in-memory expense is rejected without a write', () async {
    final repo = LocalExpenseRepository();
    await repo.addExpense('A', record('a'));
    await expectLater(
      repo.addExpense('A', record('bad', amount: double.nan)),
      throwsA(isA<ExpenseDataException>()),
    );
    expect((await repo.load('A')).single.id, 'a');
  });

  for (final throwsError in [false, true]) {
    test(
      'failed write preserves persisted data and can retry (throws: $throwsError)',
      () async {
        final prefs = ControlledPreferences();
        final repo = LocalExpenseRepository(
          preferencesLoader: () async => prefs,
        );
        await repo.addExpense('A', record('a'));
        prefs.returnFalse = !throwsError;
        prefs.throwOnWrite = throwsError;
        await expectLater(
          repo.updateExpense('A', record('a', amount: 99)),
          throwsA(isA<ExpenseDataException>()),
        );
        expect((await repo.load('A')).single.amount, 12);
        prefs.returnFalse = false;
        prefs.throwOnWrite = false;
        await repo.updateExpense('A', record('a', amount: 25));
        expect((await repo.load('A')).single.amount, 25);
      },
    );
  }

  test(
    'read/access failures are controlled and do not erase storage',
    () async {
      final prefs = ControlledPreferences();
      final repo = LocalExpenseRepository(preferencesLoader: () async => prefs);
      await repo.addExpense('A', record('a'));
      final saved = Map.of(prefs.disk);
      prefs.throwOnRead = true;
      await expectLater(repo.load('A'), throwsA(isA<ExpenseDataException>()));
      expect(prefs.disk, saved);
      final unavailable = LocalExpenseRepository(
        preferencesLoader: () async => throw StateError('Unavailable'),
      );
      await expectLater(
        unavailable.load('A'),
        throwsA(isA<ExpenseDataException>()),
      );
    },
  );

  test('empty UID is rejected and keys cannot collide through encoding', () {
    expect(
      () => LocalExpenseRepository().load(' '),
      throwsA(isA<ExpenseDataException>()),
    );
    expect(
      LocalExpenseRepository.storageKeyFor('a/b'),
      isNot(LocalExpenseRepository.storageKeyFor('a%2Fb')),
    );
  });
}
