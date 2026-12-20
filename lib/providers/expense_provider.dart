import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/services/expense_repository.dart';
import 'package:expense_tracker/services/local_expense_repository.dart';

class ExpenseProvider extends ChangeNotifier {
  ExpenseProvider({ExpenseRepository? repository})
    : _repository = repository ?? LocalExpenseRepository();

  final ExpenseRepository _repository;
  List<Expense> _expenses = [];
  String? _userId;
  int _session = 0;
  bool _loaded = false;
  bool _disposed = false;
  Future<void> _pending = Future<void>.value();

  bool isLoading = false;
  String? errorMessage;

  String? get loadError => _loaded ? null : errorMessage;
  String? get userId => _userId;
  List<Expense> get expenses => List.unmodifiable(_expenses);
  double get totalSpent =>
      _expenses.fold(0.0, (sum, expense) => sum + expense.amount);

  bool _isCurrent(String uid, int session) =>
      !_disposed && _userId == uid && _session == session;

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  /// Clears the previous account immediately. Only this UID's stored data loads.
  /// A read failure is exposed through errorMessage and can be retried via load.
  Future<void> setUser(String? uid) async {
    if (_disposed) throw StateError('ExpenseProvider has been disposed.');
    if (uid != null && uid.trim().isEmpty) {
      throw const ExpenseDataException('An active user is required.');
    }
    if (_userId == uid) return;
    _userId = uid;
    _session++;
    _expenses = [];
    _loaded = false;
    errorMessage = null;
    isLoading = uid != null;
    notifyListeners();
    if (uid != null) await load();
  }

  Future<void> load() async {
    if (_disposed) throw StateError('ExpenseProvider has been disposed.');
    final uid = _userId;
    if (uid == null) return; // Never read the old global storage key.
    final session = _session;
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    await _enqueue(() async {
      if (!_isCurrent(uid, session)) return;
      try {
        final expenses = await _repository.load(uid);
        if (!_isCurrent(uid, session)) return;
        _expenses = List.of(expenses);
        _loaded = true;
      } catch (error) {
        if (!_isCurrent(uid, session)) return;
        _loaded = false;
        errorMessage = _message(
          error,
          'Could not load expenses. Please retry.',
        );
      } finally {
        if (_isCurrent(uid, session)) {
          isLoading = false;
          notifyListeners();
        }
      }
    });
  }

  Future<void> _mutate(
    Future<List<Expense>> Function(String uid) change,
  ) async {
    final uid = _userId;
    final session = _session;
    if (uid == null || _disposed) {
      throw const ExpenseDataException('Sign in before changing expenses.');
    }
    await _enqueue(() async {
      if (!_isCurrent(uid, session)) {
        throw const ExpenseSessionChangedException();
      }
      try {
        if (!_loaded) {
          throw const ExpenseDataException(
            'Load your expenses successfully before making changes.',
          );
        }
        errorMessage = null;
        notifyListeners();
        final expenses = await change(uid);
        if (!_isCurrent(uid, session)) {
          throw const ExpenseSessionChangedException();
        }
        // Publish only after persistence succeeds; failed writes keep old state.
        _expenses = List.of(expenses);
        notifyListeners();
      } catch (error) {
        if (!_isCurrent(uid, session)) {
          throw const ExpenseSessionChangedException();
        }
        final message = _message(
          error,
          'Could not save expenses. Please retry.',
        );
        errorMessage = message;
        notifyListeners();
        if (error is ExpenseDataException) rethrow;
        throw ExpenseDataException(message);
      }
    });
  }

  Future<void> addExpense(Expense expense) =>
      _mutate((uid) => _repository.addExpense(uid, expense));

  Future<void> updateExpense(Expense expense) =>
      _mutate((uid) => _repository.updateExpense(uid, expense));

  Future<void> removeExpense(Expense expense) =>
      _mutate((uid) => _repository.removeExpense(uid, expense.id));

  String _message(Object error, String fallback) =>
      error is ExpenseDataException ? error.message : fallback;

  @override
  void dispose() {
    _disposed = true;
    _session++;
    super.dispose();
  }
}
