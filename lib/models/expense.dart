import 'package:uuid/uuid.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final formatter = DateFormat.yMd();

const uuid = Uuid();

// These names are also the existing on-device JSON values; keep them compatible.
// ignore: constant_identifier_names
enum Category { Food, Transport, Shopping, Bills, Entertainment, Health, Other }

const categoryIcons = {
  Category.Food: Icons.lunch_dining,
  Category.Transport: Icons.directions_bus,
  Category.Shopping: Icons.shopping_bag,
  Category.Bills: Icons.receipt_long,
  Category.Entertainment: Icons.sports_esports,
  Category.Health: Icons.health_and_safety,
  Category.Other: Icons.more_horiz,
};

class Expense {
  Expense({
    String? id,
    required this.title,
    required this.amount,
    required this.date,
    required this.category,
    this.note,
  }) : id = id ?? uuid.v4();

  final String id;
  final String title;
  final double amount;
  final DateTime date;
  final Category category;
  final String? note; // optional

  String get formattedDate {
    return formatter.format(date);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'amount': amount,
    'date': date.toIso8601String(),
    'category': category.name,
    'note': note,
  };

  factory Expense.fromJson(Map<String, dynamic> json) {
    String requiredText(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Expense $key must be a non-empty string.');
      }
      return value;
    }

    final id = requiredText('id');
    final title = requiredText('title');
    final amount = json['amount'];
    if (amount is! num || !amount.isFinite || amount <= 0) {
      throw const FormatException(
        'Expense amount must be finite and positive.',
      );
    }
    final dateText = requiredText('date');
    final parts = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,6})?(?:Z|([+-])(\d{2}):(\d{2}))?)?$',
    ).firstMatch(dateText);
    final date = DateTime.tryParse(dateText);
    if (parts == null || date == null) {
      throw const FormatException('Expense date must be a valid ISO date.');
    }
    final year = int.parse(parts[1]!);
    final month = int.parse(parts[2]!);
    final day = int.parse(parts[3]!);
    if (month < 1 ||
        month > 12 ||
        day < 1 ||
        day > DateTime(year, month + 1, 0).day ||
        int.parse(parts[4] ?? '0') > 23 ||
        int.parse(parts[5] ?? '0') > 59 ||
        int.parse(parts[6] ?? '0') > 59 ||
        int.parse(parts[8] ?? '0') > 23 ||
        int.parse(parts[9] ?? '0') > 59) {
      throw const FormatException('Expense date contains invalid components.');
    }
    final categoryName = requiredText('category');
    final category = Category.values.where(
      (value) => value.name == categoryName,
    );
    if (category.isEmpty) {
      throw const FormatException('Expense category is unknown.');
    }
    final note = json['note'];
    if (note != null && note is! String) {
      throw const FormatException('Expense note must be a string or null.');
    }
    return Expense(
      id: id,
      title: title,
      amount: amount.toDouble(),
      date: date,
      category: category.single,
      note: note as String?,
    );
  }
}
