import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ExpenseCurrency {
  usd('USD'),
  tryLira('TRY'),
  eur('EUR');

  const ExpenseCurrency(this.code);

  final String code;

  String format(double amount, {String? locale}) {
    return NumberFormat.simpleCurrency(
      name: code,
      locale: locale,
    ).format(amount);
  }
}

enum CurrencyLoadStatus { signedOut, loading, ready, error }

abstract final class CurrencyPreferences {
  static final _current = ValueNotifier(ExpenseCurrency.usd);
  static final _status = ValueNotifier(CurrencyLoadStatus.signedOut);
  static String? _userId;
  static int _generation = 0;
  static Future<void>? _pendingWrite;

  static String? get userId => _userId;
  static ValueListenable<ExpenseCurrency> get current => _current;
  static ValueListenable<CurrencyLoadStatus> get status => _status;

  static Future<void> setUser(String? uid) async {
    _userId = uid;
    try {
      await load();
    } catch (_) {
      // Settings exposes the error state and lets the user retry.
    }
  }

  static Future<ExpenseCurrency> load() async {
    final uid = _userId;
    final generation = ++_generation;
    _status.value = uid == null
        ? CurrencyLoadStatus.signedOut
        : CurrencyLoadStatus.loading;
    _current.value = ExpenseCurrency.usd;
    if (uid == null) return ExpenseCurrency.usd;

    try {
      final pendingWrite = _pendingWrite;
      if (pendingWrite != null) {
        try {
          await pendingWrite;
        } catch (_) {
          // Restore the last persisted value after a failed write.
        }
      }
      if (generation != _generation) return ExpenseCurrency.usd;
      final preferences = await SharedPreferences.getInstance();
      final code = preferences.getString('expense_currency.$uid');
      final currency = code == null
          ? ExpenseCurrency.usd
          : ExpenseCurrency.values.firstWhere((value) => value.code == code);
      if (generation == _generation) {
        _current.value = currency;
        _status.value = CurrencyLoadStatus.ready;
      }
      return currency;
    } catch (_) {
      if (generation != _generation) return ExpenseCurrency.usd;
      _status.value = CurrencyLoadStatus.error;
      rethrow;
    }
  }

  static Future<void> save(ExpenseCurrency currency) async {
    final uid = _userId;
    if (uid == null ||
        _status.value != CurrencyLoadStatus.ready ||
        _pendingWrite != null) {
      throw StateError('Currency preferences are unavailable.');
    }

    final generation = _generation;
    final write = _write(uid, currency, generation);
    _pendingWrite = write;
    try {
      await write;
      if (generation == _generation) _current.value = currency;
    } finally {
      _pendingWrite = null;
    }
  }

  static Future<void> _write(
    String uid,
    ExpenseCurrency currency,
    int generation,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    if (generation != _generation) return;
    try {
      if (!await preferences.setString('expense_currency.$uid', currency.code)) {
        throw StateError('Could not save the expense currency.');
      }
    } catch (_) {
      // Discard any optimistic change in the SharedPreferences cache.
      await preferences.reload();
      rethrow;
    }
  }
}
