import 'package:expense_tracker/models/expense.dart';

/// Each successful mutation returns the complete persisted list for that user.
/// Failures must leave the previous list intact and complete with an error.
abstract class ExpenseRepository {
  Future<List<Expense>> load(String userId);
  Future<List<Expense>> addExpense(String userId, Expense expense);
  Future<List<Expense>> updateExpense(String userId, Expense expense);
  Future<List<Expense>> removeExpense(String userId, String expenseId);
}

class ExpenseDataException implements Exception {
  const ExpenseDataException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ExpenseSessionChangedException extends ExpenseDataException {
  const ExpenseSessionChangedException()
    : super('Your session changed. Reopen the form before saving.');
}
