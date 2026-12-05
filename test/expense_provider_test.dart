import 'dart:async';

import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/services/expense_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Expense record(String id, {double amount = 10}) => Expense(
  id: id,
  title: id,
  amount: amount,
  date: DateTime(2026, 12, 5),
  category: Category.Food,
);

class ControlledRepository implements ExpenseRepository {
  final data = <String, List<Expense>>{};
  final reads = <String>[];
  final writes = <String>[];
  final readStarted = Completer<void>();
  final writeStarted = Completer<void>();
  Completer<void>? readGate;
  Completer<void>? writeGate;
  String? failReadFor;
  bool failWrites = false;

  @override
  Future<List<Expense>> load(String userId) async {
    reads.add(userId);
    if (!readStarted.isCompleted) readStarted.complete();
    await readGate?.future;
    if (failReadFor == userId) throw const ExpenseDataException('Read failed');
    return List.of(data[userId] ?? []);
  }

  Future<List<Expense>> change(
    String userId,
    void Function(List<Expense>) action,
  ) async {
    writes.add(userId);
    if (!writeStarted.isCompleted) writeStarted.complete();
    await writeGate?.future;
    if (failWrites) throw const ExpenseDataException('Write failed');
    final next = List<Expense>.of(data[userId] ?? []);
    action(next);
    data[userId] = next;
    return List.of(next);
  }

  @override
  Future<List<Expense>> addExpense(String userId, Expense expense) =>
      change(userId, (list) => list.add(expense));
  @override
  Future<List<Expense>> updateExpense(String userId, Expense expense) => change(
    userId,
    (list) => list[list.indexWhere((e) => e.id == expense.id)] = expense,
  );
  @override
  Future<List<Expense>> removeExpense(String userId, String expenseId) =>
      change(userId, (list) => list.removeWhere((e) => e.id == expenseId));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('signed-out load does no I/O and signed-out mutations fail', () async {
    final repo = ControlledRepository();
    final provider = ExpenseProvider(repository: repo);
    addTearDown(provider.dispose);
    await provider.load();
    await provider.setUser(null);
    expect(provider.userId, isNull);
    expect(provider.isLoading, isFalse);
    expect(provider.expenses, isEmpty);
    for (final operation in [
      provider.addExpense,
      provider.updateExpense,
      provider.removeExpense,
    ]) {
      await expectLater(
        operation(record('a')),
        throwsA(isA<ExpenseDataException>()),
      );
    }
    expect(repo.reads, isEmpty);
    expect(repo.writes, isEmpty);
  });

  test(
    'two users have isolated persistent CRUD across fresh providers',
    () async {
      final provider = ExpenseProvider();
      addTearDown(provider.dispose);
      await provider.setUser('A');
      await provider.addExpense(record('a'));
      await provider.updateExpense(record('a', amount: 25));
      await provider.setUser('B');
      expect(provider.expenses, isEmpty);
      await provider.addExpense(record('b', amount: 40));
      await provider.setUser(null);
      expect(provider.expenses, isEmpty);
      expect(provider.userId, isNull);
      final restored = ExpenseProvider();
      addTearDown(restored.dispose);
      await restored.setUser('A');
      expect(restored.expenses.single.id, 'a');
      expect(restored.totalSpent, 25);
      await restored.load();
      await restored.load();
      expect(restored.expenses, hasLength(1));
      expect(() => restored.expenses.clear(), throwsUnsupportedError);
      await restored.removeExpense(restored.expenses.single);
      await restored.setUser('B');
      expect(restored.expenses.single.id, 'b');
      await restored.setUser('A');
      expect(restored.expenses, isEmpty);
    },
  );

  test(
    'pending old-account read/error cannot replace the new account state',
    () async {
      final gate = Completer<void>();
      final repo = ControlledRepository()
        ..readGate = gate
        ..failReadFor = 'A';
      repo.data['B'] = [record('b')];
      final provider = ExpenseProvider(repository: repo);
      addTearDown(provider.dispose);
      final a = provider.setUser('A');
      await repo.readStarted.future;
      final b = provider.setUser('B');
      expect(provider.userId, 'B');
      expect(provider.expenses, isEmpty);
      expect(provider.isLoading, isTrue);
      repo.readGate = null;
      gate.complete();
      await Future.wait([a, b]);
      expect(provider.expenses.single.id, 'b');
      expect(provider.errorMessage, isNull);
      expect(provider.isLoading, isFalse);
    },
  );

  test(
    'switch and logout clear visible data synchronously without deleting it',
    () async {
      final repo = ControlledRepository();
      repo.data['A'] = [record('a')];
      final provider = ExpenseProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.setUser('A');
      final switching = provider.setUser('B');
      expect(provider.expenses, isEmpty);
      await switching;
      await provider.setUser(null);
      expect(repo.data['A']!.single.id, 'a');
      expect(provider.errorMessage, isNull);
      expect(provider.isLoading, isFalse);
    },
  );

  test(
    'in-flight old-user write cannot publish success or new-user data',
    () async {
      final gate = Completer<void>();
      final repo = ControlledRepository()..writeGate = gate;
      final provider = ExpenseProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.setUser('A');
      final save = provider.addExpense(record('a'));
      final failedSave = expectLater(
        save,
        throwsA(isA<ExpenseSessionChangedException>()),
      );
      await repo.writeStarted.future;
      final switching = provider.setUser('B');
      expect(provider.expenses, isEmpty);
      gate.complete();
      await failedSave;
      await switching;
      expect(provider.expenses, isEmpty);
      expect(provider.errorMessage, isNull);
      expect(repo.data['A']!.single.id, 'a');
      expect(repo.data['B'], isNull);
    },
  );

  test(
    'queued old-session write is cancelled before I/O, including A-B-A',
    () async {
      final gate = Completer<void>();
      final repo = ControlledRepository()..writeGate = gate;
      final provider = ExpenseProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.setUser('A');
      final first = provider.addExpense(record('a'));
      final firstResult = expectLater(
        first,
        throwsA(isA<ExpenseSessionChangedException>()),
      );
      await repo.writeStarted.future;
      final second = provider.addExpense(record('must-not-write'));
      final secondResult = expectLater(
        second,
        throwsA(isA<ExpenseSessionChangedException>()),
      );
      final b = provider.setUser('B');
      final a = provider.setUser('A');
      gate.complete();
      await Future.wait([firstResult, secondResult, b, a]);
      expect(repo.writes, ['A']);
      expect(repo.reads, ['A', 'A']);
      expect(provider.expenses.single.id, 'a');
    },
  );

  test(
    'state waits for persistence and failed writes leave it intact with retry',
    () async {
      final gate = Completer<void>();
      final repo = ControlledRepository();
      repo.data['A'] = [record('a')];
      final provider = ExpenseProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.setUser('A');
      repo.writeGate = gate;
      repo.failWrites = true;
      final saving = provider.updateExpense(record('a', amount: 50));
      final failedSave = expectLater(
        saving,
        throwsA(isA<ExpenseDataException>()),
      );
      await repo.writeStarted.future;
      expect(provider.expenses.single.amount, 10);
      gate.complete();
      await failedSave;
      expect(provider.expenses.single.amount, 10);
      expect(provider.errorMessage, 'Write failed');
      repo.failWrites = false;
      repo.writeGate = null;
      await provider.updateExpense(record('a', amount: 50));
      expect(provider.expenses.single.amount, 50);
      expect(provider.errorMessage, isNull);
      repo.failWrites = true;
      await expectLater(
        provider.removeExpense(provider.expenses.single),
        throwsA(isA<ExpenseDataException>()),
      );
      expect(provider.expenses.single.id, 'a');
    },
  );

  test(
    'load error is visible, blocks changes, and recovers on retry',
    () async {
      final repo = ControlledRepository()..failReadFor = 'A';
      final provider = ExpenseProvider(repository: repo);
      addTearDown(provider.dispose);
      await provider.setUser('A');
      expect(provider.errorMessage, 'Read failed');
      expect(provider.isLoading, isFalse);
      await expectLater(
        provider.addExpense(record('a')),
        throwsA(isA<ExpenseDataException>()),
      );
      expect(repo.writes, isEmpty);
      repo.failReadFor = null;
      await provider.load();
      await provider.addExpense(record('a'));
      expect(provider.errorMessage, isNull);
      expect(provider.expenses.single.id, 'a');
    },
  );

  test(
    'rapid mutations and refresh retain every successfully written change',
    () async {
      final provider = ExpenseProvider();
      addTearDown(provider.dispose);
      await provider.setUser('A');
      await Future.wait([
        provider.addExpense(record('a')),
        provider.addExpense(record('b')),
        provider.updateExpense(record('a', amount: 25)),
        provider.load(),
        provider.removeExpense(record('b')),
      ]);
      expect(provider.expenses.single.amount, 25);
      await provider.load();
      expect(provider.expenses.single.amount, 25);
    },
  );

  test('disposing while a load completes does not notify listeners', () async {
    final gate = Completer<void>();
    final repo = ControlledRepository()..readGate = gate;
    final provider = ExpenseProvider(repository: repo);
    var notifications = 0;
    provider.addListener(() => notifications++);
    final loading = provider.setUser('A');
    await repo.readStarted.future;
    provider.dispose();
    final before = notifications;
    gate.complete();
    await loading;
    expect(notifications, before);
  });
}
