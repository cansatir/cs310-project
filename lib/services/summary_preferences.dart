import 'package:shared_preferences/shared_preferences.dart';

/// Stores only the selected month, never the expense totals.
class SummaryPreferences {
  SummaryPreferences({
    Future<SharedPreferences> Function()? preferencesLoader,
    DateTime Function()? now,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now;

  static final instance = SummaryPreferences();

  final Future<SharedPreferences> Function() _preferencesLoader;
  final DateTime Function() _now;
  Future<void>? _pending;

  static String storageKeyFor(String userId) {
    if (userId.trim().isEmpty) {
      throw ArgumentError.value(
        userId,
        'userId',
        'An active user is required.',
      );
    }
    return 'summary_month.${Uri.encodeComponent(userId)}';
  }

  // A reopened screen (or a switched account) must not read an unfinished write.
  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = (_pending ?? Future<void>.value()).then((_) => action());
    final settled = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _pending = settled;
    settled.then((_) {
      if (identical(_pending, settled)) _pending = null;
    });
    return result;
  }

  Future<DateTime> load(String userId) async {
    final key = storageKeyFor(userId);
    return _enqueue(() async {
      final preferences = await _preferencesLoader();
      await preferences.reload();
      final saved = preferences.getString(key);
      final match = saved == null
          ? null
          : RegExp(r'^(\d{4})-(\d{2})$').firstMatch(saved);
      if (match != null) {
        final year = int.parse(match[1]!);
        final month = int.parse(match[2]!);
        if (year > 0 && month >= 1 && month <= 12) {
          return DateTime(year, month);
        }
      }
      final current = _now();
      return DateTime(current.year, current.month);
    });
  }

  Future<void> save(String userId, DateTime month) async {
    final key = storageKeyFor(userId);
    if (month.year < 1 || month.year > 9999) {
      throw ArgumentError.value(month, 'month', 'Unsupported year.');
    }
    final value =
        '${month.year.toString().padLeft(4, '0')}-'
        '${month.month.toString().padLeft(2, '0')}';
    await _enqueue(() async {
      final preferences = await _preferencesLoader();
      try {
        if (!await preferences.setString(key, value)) {
          throw StateError('Could not save the selected month.');
        }
      } catch (_) {
        // SharedPreferences updates its cache before confirming the write.
        // Restore the persisted value before any subsequent read.
        await preferences.reload();
        rethrow;
      }
    });
  }
}
