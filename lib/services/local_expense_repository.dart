import 'dart:convert';

import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/services/expense_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalExpenseRepository implements ExpenseRepository {
  LocalExpenseRepository({
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesLoader;
  Future<void> _pending = Future<void>.value();

  static String storageKeyFor(String userId) {
    if (userId.trim().isEmpty) {
      throw const ExpenseDataException('An active user is required.');
    }
    return 'expenses.${Uri.encodeComponent(userId)}';
  }

  // Serialize read/modify/write operations so rapid mutations cannot overwrite
  // one another. A failed operation must not poison subsequent attempts.
  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<List<Expense>> _read(SharedPreferences prefs, String key) async {
    try {
      // SharedPreferences caches writes before the platform confirms them.
      // Reload authoritative storage so a failed write is never read as success.
      await prefs.reload();
      final saved = prefs.getString(key);
      if (saved == null) return [];
      final decoded = jsonDecode(saved);
      if (decoded is! List) throw const FormatException('Expected a list.');
      final ids = <String>{};
      return decoded.map((entry) {
        if (entry is! Map<String, dynamic>) {
          throw const FormatException('Expected an expense object.');
        }
        final expense = Expense.fromJson(entry);
        if (!ids.add(expense.id)) {
          throw const FormatException('Duplicate expense ID.');
        }
        return expense;
      }).toList();
    } on FormatException {
      throw const ExpenseDataException(
        'Stored expenses are invalid. Your saved data has not been changed.',
      );
    } catch (_) {
      throw const ExpenseDataException(
        'Could not read expenses. Please retry.',
      );
    }
  }

  Future<List<Expense>> _withPreferences(
    String userId,
    Future<List<Expense>> Function(SharedPreferences prefs, String key) action,
  ) {
    final key = storageKeyFor(userId);
    return _enqueue(() async {
      try {
        return await action(await _preferencesLoader(), key);
      } on ExpenseDataException {
        rethrow;
      } catch (_) {
        throw const ExpenseDataException(
          'Could not access expense storage. Please retry.',
        );
      }
    });
  }

  @override
  Future<List<Expense>> load(String userId) => _withPreferences(userId, _read);

  Future<List<Expense>> _mutate(
    String userId,
    void Function(List<Expense> expenses) change,
  ) => _withPreferences(userId, (prefs, key) async {
    final expenses = await _read(prefs, key);
    change(expenses);
    // Also validate in-memory records before allowing a corrupt write.
    late final String encoded;
    try {
      for (final expense in expenses) {
        Expense.fromJson(expense.toJson());
      }
      encoded = jsonEncode(
        expenses.map((expense) => expense.toJson()).toList(),
      );
    } on FormatException {
      throw const ExpenseDataException('The expense contains invalid data.');
    }
    try {
      if (!await prefs.setString(key, encoded)) {
        throw const ExpenseDataException(
          'Could not save expenses. Please retry.',
        );
      }
    } catch (_) {
      throw const ExpenseDataException(
        'Could not save expenses. Please retry.',
      );
    }
    return expenses;
  });

  @override
  Future<List<Expense>> addExpense(String userId, Expense expense) =>
      _mutate(userId, (expenses) {
        if (expenses.any((existing) => existing.id == expense.id)) {
          throw const ExpenseDataException('This expense already exists.');
        }
        expenses.add(expense);
      });

  @override
  Future<List<Expense>> updateExpense(String userId, Expense expense) =>
      _mutate(userId, (expenses) {
        final index = expenses.indexWhere(
          (existing) => existing.id == expense.id,
        );
        if (index == -1) {
          throw const ExpenseDataException('The expense no longer exists.');
        }
        expenses[index] = expense;
      });

  @override
  Future<List<Expense>> removeExpense(String userId, String expenseId) =>
      _mutate(userId, (expenses) {
        final index = expenses.indexWhere((expense) => expense.id == expenseId);
        if (index == -1) {
          throw const ExpenseDataException('The expense no longer exists.');
        }
        expenses.removeAt(index);
      });
}
