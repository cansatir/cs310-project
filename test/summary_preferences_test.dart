import 'package:expense_tracker/services/summary_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FailingPreferences implements SharedPreferences {
  final disk = <String, Object>{};
  final cache = <String, Object>{};
  bool failRead = false;
  bool failWrite = false;
  bool throwWrite = false;

  @override
  Future<void> reload() async {
    if (failRead) throw StateError('Read failed.');
    cache
      ..clear()
      ..addAll(disk);
  }

  @override
  String? getString(String key) => cache[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    cache[key] = value;
    if (throwWrite) throw StateError('Write failed.');
    if (failWrite) return false;
    disk[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final now = DateTime(2026, 12, 20);
  SummaryPreferences service() => SummaryPreferences(now: () => now);

  test('defaults to the current month and ignores unscoped storage', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('summary_month', '2025-01');
    expect(await service().load('A'), DateTime(2026, 12));
    expect(prefs.getString('summary_month'), '2025-01');
  });

  test('persists independent months, including the year, per UID', () async {
    final preferences = service();
    await preferences.save('A', DateTime(2025, 12, 15));
    await preferences.save('B', DateTime(2026, 1));

    final reopened = service();
    expect(await reopened.load('A'), DateTime(2025, 12));
    expect(await reopened.load('B'), DateTime(2026, 1));
    expect(await reopened.load('C'), DateTime(2026, 12));
    expect(
      SummaryPreferences.storageKeyFor('a/b'),
      isNot(SummaryPreferences.storageKeyFor('a%2Fb')),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {
      SummaryPreferences.storageKeyFor('A'),
      SummaryPreferences.storageKeyFor('B'),
    });
  });

  test('malformed month values fall back without altering storage', () async {
    final prefs = await SharedPreferences.getInstance();
    final key = SummaryPreferences.storageKeyFor('A');
    for (final invalid in ['not a date', '2026-13', '2026-00', '0000-01']) {
      await prefs.setString(key, invalid);
      expect(await service().load('A'), DateTime(2026, 12));
      expect(prefs.getString(key), invalid);
    }
  });

  test('rejects empty user IDs without creating a global key', () async {
    await expectLater(service().load(' '), throwsArgumentError);
    await expectLater(service().save('', now), throwsArgumentError);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('queued writes and restores run in order', () async {
    final preferences = service();
    final first = preferences.save('A', DateTime(2025, 12));
    final second = preferences.save('A', DateTime(2026, 1));
    final load = preferences.load('A');
    await Future.wait([first, second]);
    expect(await load, DateTime(2026, 1));
  });

  for (final throwsError in [false, true]) {
    test(
      'failed write retains previous month (throws: $throwsError)',
      () async {
        final prefs = FailingPreferences();
        final preferences = SummaryPreferences(
          preferencesLoader: () async => prefs,
          now: () => now,
        );
        await preferences.save('A', DateTime(2026, 1));
        prefs.failWrite = !throwsError;
        prefs.throwWrite = throwsError;
        await expectLater(
          preferences.save('A', DateTime(2026, 2)),
          throwsStateError,
        );
        expect(await preferences.load('A'), DateTime(2026, 1));
        prefs.failWrite = false;
        prefs.throwWrite = false;
        await preferences.save('A', DateTime(2026, 2));
        expect(await preferences.load('A'), DateTime(2026, 2));
      },
    );
  }

  test('read error is reported and can be retried', () async {
    final prefs = FailingPreferences();
    final preferences = SummaryPreferences(
      preferencesLoader: () async => prefs,
      now: () => now,
    );
    await preferences.save('A', DateTime(2026, 4));
    prefs.failRead = true;
    await expectLater(preferences.load('A'), throwsStateError);
    prefs.failRead = false;
    expect(await preferences.load('A'), DateTime(2026, 4));
  });
}
