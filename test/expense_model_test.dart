import 'package:expense_tracker/models/expense.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> expenseJson() => {
  'id': 'expense-1',
  'title': 'Lunch',
  'amount': 12.5,
  'date': '2026-12-05T12:30:00.000Z',
  'category': 'Food',
  'note': 'With friends',
};

void main() {
  test('round trips all fields without inventing an ID', () {
    final expense = Expense.fromJson(expenseJson());
    expect(expense.toJson(), expenseJson());
    expect(Expense.fromJson({...expenseJson(), 'amount': 12}).amount, 12.0);
    expect(Expense.fromJson(expenseJson()..remove('note')).note, isNull);
    expect(Expense.fromJson({...expenseJson(), 'note': null}).note, isNull);
  });

  for (final key in ['id', 'title', 'amount', 'date', 'category']) {
    test('rejects missing/null required $key', () {
      expect(
        () => Expense.fromJson(expenseJson()..remove(key)),
        throwsFormatException,
      );
      expect(
        () => Expense.fromJson({...expenseJson(), key: null}),
        throwsFormatException,
      );
    });
  }

  final invalid = <String, List<Object>>{
    'id': ['', '  ', 1],
    'title': ['', '  ', false],
    'amount': [
      '12',
      0,
      -1,
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ],
    'date': [
      '',
      'not-a-date',
      12,
      '2026-02-30',
      '2026-13-01',
      '2026-01-01T25:00:00',
      '2026-01-01T12:60:00',
    ],
    'category': ['', 'food', 'Unknown', 1],
    'note': [1, <String>[]],
  };
  for (final entry in invalid.entries) {
    for (var index = 0; index < entry.value.length; index++) {
      test('rejects invalid ${entry.key} case $index', () {
        expect(
          () => Expense.fromJson({
            ...expenseJson(),
            entry.key: entry.value[index],
          }),
          throwsFormatException,
        );
      });
    }
  }
}
